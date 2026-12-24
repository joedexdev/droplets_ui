"""Small stdlib regressions, including the actual checked-in schema v1."""

import copy
import json
from pathlib import Path
import subprocess
import sys
import tempfile
import unittest

import semantic_delta as delta


ROOT = Path(__file__).resolve().parents[2]
BASELINE = ROOT / "docs" / "public-api-snapshot.json"
ENTRY = "package:liquidglass_ui/liquidglass_ui.dart"


def optional(name="extra", default="null"):
    return {"name": name, "type": "Object?", "kind": "optionalNamed", "default": default}


def required(name, kind="requiredPositional"):
    return {"name": name, "type": "int", "kind": kind}


def callable_node(kind, name, parameters=()):
    value = {
        "kind": kind, "name": name, "typeParameters": [],
        "parameters": list(parameters), "returnType": "A" if kind == "constructor" else "void",
    }
    if kind == "constructor":
        value.update({"const": True, "factory": False})
    return value


def field(name="extra", static=False):
    value = {"kind": "field", "name": name, "type": "Object?",
             "final": True, "readable": True, "writable": False}
    if static:
        value["static"] = True
    return value


def fixture():
    return {
        "schemaVersion": 1, "dartSdk": "3.14.4", "analyzer": "14.8.0",
        "libraries": {ENTRY: {"A": {
            "definedIn": "package:liquidglass_ui/src/a.dart",
            "kind": "class", "name": "A", "typeParameters": [],
            **{key: False for key in delta.CLASS_FLAGS},
            "supertype": "Object", "mixins": [], "interfaces": [],
            "members": [
                callable_node("constructor", "", [required("x"), optional("old")]),
                callable_node("method", "run", [required("a"), required("b")]),
            ],
        }}},
    }


def members(value):
    return value["libraries"][ENTRY]["A"]["members"]


def categories(before, after):
    return [change["category"] for change in delta.compare(before, after)]


class DeltaTests(unittest.TestCase):
    def setUp(self):
        self.before = fixture()
        self.after = copy.deepcopy(self.before)

    def test_constructor_optional_named_only(self):
        members(self.after)[0]["parameters"].insert(1, optional("new"))
        self.assertEqual(categories(self.before, self.after),
                         ["additive_constructor_optional_named"])

    def test_constructor_addition_with_existing_default_change(self):
        params = members(self.after)[0]["parameters"]
        params[1]["default"] = "'different'"
        params.append(optional())
        self.assertCountEqual(categories(self.before, self.after),
                              ["default_value_hazard", "signature_addition_review"])

    def test_constructor_const_change_prevents_additive_label(self):
        ctor = members(self.after)[0]
        ctor["const"] = False
        ctor["parameters"].append(optional())
        self.assertCountEqual(categories(self.before, self.after),
                              ["existing_signature_hazard", "signature_addition_review"])

    def test_required_named_and_removed_named(self):
        members(self.after)[0]["parameters"][1] = required("replacement", "requiredNamed")
        self.assertCountEqual(categories(self.before, self.after),
                              ["existing_signature_hazard", "parameter_removal_hazard"])

    def test_positional_order_and_arity(self):
        params = members(self.after)[1]["parameters"]
        params.reverse()
        self.assertEqual(categories(self.before, self.after),
                         ["existing_signature_hazard"] * 2)
        params.pop()
        self.assertIn("existing_signature_hazard", categories(self.before, self.after))

    def test_required_optional_kind_and_type(self):
        params = members(self.after)[1]["parameters"]
        params[1] = {"name": "b", "kind": "optionalPositional",
                     "type": "num", "default": "0"}
        self.assertCountEqual(categories(self.before, self.after),
                              ["existing_signature_hazard", "default_value_hazard"])

    def test_named_order_not_misclassified(self):
        members(self.before)[0]["parameters"].append(optional("next"))
        self.after = copy.deepcopy(self.before)
        params = members(self.after)[0]["parameters"]
        params[1], params[2] = params[2], params[1]
        self.assertEqual(categories(self.before, self.after), ["parameter_order_review"])

    def test_implementer_hazard_for_new_instance_field_and_method(self):
        members(self.after).extend([field(), callable_node("method", "newMethod")])
        self.assertEqual(categories(self.before, self.after), ["implementer_hazard"] * 2)

    def test_implementer_hazard_for_existing_method_optional_addition(self):
        members(self.after)[1]["parameters"].append(optional())
        self.assertEqual(categories(self.before, self.after), ["implementer_hazard"])

    def test_static_and_constructor_additions_not_automatic_pass(self):
        members(self.after).extend([field(static=True), callable_node("constructor", "named")])
        self.assertCountEqual(categories(self.before, self.after),
                              ["member_addition_review", "constructor_addition_review"])

    def test_member_and_export_removal(self):
        members(self.after).pop()
        self.assertEqual(categories(self.before, self.after), ["member_removal_hazard"])
        del self.after["libraries"][ENTRY]["A"]
        self.assertEqual(categories(self.before, self.after), ["export_removal_hazard"])

    def test_hierarchy_return_type_and_defining_library(self):
        obj = self.after["libraries"][ENTRY]["A"]
        obj["final"] = True
        obj["supertype"] = "Other"
        obj["definedIn"] = "package:liquidglass_ui/src/new.dart"
        members(self.after)[1]["returnType"] = "int"
        self.assertCountEqual(categories(self.before, self.after), [
            "hierarchy_modifier_hazard", "hierarchy_modifier_hazard",
            "defining_library_hazard", "existing_signature_hazard",
        ])

    def test_schema_mismatch_and_unknown_field_fail_closed(self):
        self.after["schemaVersion"] = 2
        with self.assertRaises(delta.SnapshotError):
            delta.compare(self.before, self.after)
        self.after["schemaVersion"] = 1
        members(self.after)[0]["newFlag"] = True
        with self.assertRaises(delta.SnapshotError):
            delta.compare(self.before, self.after)

    def test_duplicate_member_and_missing_default_fail_closed(self):
        members(self.after).append(copy.deepcopy(members(self.after)[0]))
        with self.assertRaises(delta.SnapshotError):
            delta.compare(self.before, self.after)
        members(self.after).pop()
        del members(self.after)[0]["parameters"][1]["default"]
        with self.assertRaises(delta.SnapshotError):
            delta.compare(self.before, self.after)

    def test_cli_read_only_and_exit_codes(self):
        script = Path(delta.__file__)
        with tempfile.TemporaryDirectory() as temp:
            before = Path(temp) / "before.json"
            after = Path(temp) / "after.json"
            before.write_text(json.dumps(self.before), encoding="utf-8")
            members(self.after)[0]["parameters"].append(optional())
            after.write_text(json.dumps(self.after), encoding="utf-8")
            original = before.read_bytes(), after.read_bytes()

            def run(a, b):
                return subprocess.run([sys.executable, "-B", str(script), str(a), str(b)],
                                      capture_output=True, text=True, check=False)

            unchanged = run(before, before)
            self.assertEqual(unchanged.returncode, 0, unchanged.stderr)
            self.assertEqual(json.loads(unchanged.stdout)["compatibility"], "not_determined")
            changed = run(before, after)
            self.assertEqual(changed.returncode, 1, changed.stderr)
            report = json.loads(changed.stdout)
            self.assertEqual(report["status"], "review_required")
            self.assertEqual(report["compatibility"], "not_determined")
            self.assertEqual(report["counts"], {"additive_constructor_optional_named": 1})
            self.assertEqual(changed.stdout, run(before, after).stdout)
            self.assertEqual(original, (before.read_bytes(), after.read_bytes()))
            after.write_text('{"schemaVersion":1,"schemaVersion":2}', encoding="utf-8")
            invalid = run(before, after)
            self.assertEqual(invalid.returncode, 2)
            self.assertIn("duplicate JSON key", invalid.stderr)
            self.assertEqual(invalid.stdout, "")


class ActualBaselineTests(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.baseline, cls.digest = delta.load(BASELINE)

    def test_actual_schema_self_comparison(self):
        self.assertEqual(delta.compare(self.baseline, self.baseline), [])

    def test_actual_button_constructor_and_field_delta(self):
        candidate = copy.deepcopy(self.baseline)
        button = candidate["libraries"][ENTRY]["LiquidButton"]
        ctor = next(m for m in button["members"]
                    if m["kind"] == "constructor" and m["name"] == "")
        # Synthetic mutation of real generated data, not a generated
        # successor snapshot or evidence of runtime compatibility.
        ctor["parameters"].append(optional("syntheticDeltaProbe"))
        button["members"].append(field("syntheticDeltaProbe"))
        self.assertCountEqual(categories(self.baseline, candidate),
                              ["additive_constructor_optional_named", "implementer_hazard"])

    def test_actual_enum_reorder_and_addition(self):
        candidate = copy.deepcopy(self.baseline)
        enum = candidate["libraries"][ENTRY]["LiquidQuality"]
        enum["enumOrder"].reverse()
        self.assertEqual(categories(self.baseline, candidate),
                         ["enum_exhaustiveness_index_hazard"])
        new_constant = copy.deepcopy(next(
            m for m in enum["members"] if m["kind"] == "enumConstant"))
        new_constant["name"] = "syntheticDeltaProbe"
        enum["members"].append(new_constant)
        enum["enumOrder"].append(new_constant["name"])
        self.assertEqual(categories(self.baseline, candidate),
                         ["enum_exhaustiveness_index_hazard"] * 2)

    def test_actual_reexport_review_is_entrypoint_scoped(self):
        candidate = copy.deepcopy(self.baseline)
        del candidate["libraries"]["package:liquidglass_ui/advanced.dart"]["LiquidMaterial"]
        changes = delta.compare(self.baseline, candidate)
        self.assertEqual(len(changes), 1)
        self.assertEqual(changes[0]["category"], "export_removal_hazard")
        self.assertEqual(changes[0]["location"],
                         "package:liquidglass_ui/advanced.dart::LiquidMaterial")


if __name__ == "__main__":
    unittest.main()
