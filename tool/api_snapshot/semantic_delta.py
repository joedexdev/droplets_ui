"""Read-only, conservative review of two generated Dart API schema-v1 files."""

import argparse
from collections import Counter
import hashlib
import json
from pathlib import Path
import sys


class SnapshotError(ValueError):
    """Unknown or malformed snapshot; do not draw compatibility conclusions."""


INSTANCES = {"class", "enum", "mixin", "extension", "extensionType"}
INTERFACES = INSTANCES - {"extension"}
CALLABLES = {"constructor", "function", "method", "getter", "setter"}
VARIABLES = {"field", "variable", "enumConstant", "representation"}
TOP_LEVEL = INSTANCES | {"typedef", "function", "getter", "setter", "variable"}
MEMBERS = {"constructor", "field", "enumConstant", "getter", "setter", "method"}
PARAMETER_KINDS = {
    "requiredNamed", "optionalNamed", "requiredPositional", "optionalPositional",
}
CLASS_FLAGS = {"abstract", "base", "final", "interface", "sealed", "mixinClass"}


def fail(path, message):
    raise SnapshotError(f"{path}: {message}")


def fields(value, required, optional, path):
    if not isinstance(value, dict):
        fail(path, "expected object")
    missing = required - value.keys()
    unknown = value.keys() - required - optional
    if missing or unknown:
        fail(path, f"missing fields {sorted(missing)}; unknown fields {sorted(unknown)}")


def string(value, path, *, nullable=False, empty=False):
    if nullable and value is None:
        return
    if not isinstance(value, str) or (not empty and not value):
        fail(path, "expected string")


def boolean(value, path):
    if type(value) is not bool:
        fail(path, "expected boolean")


def array(value, path):
    if not isinstance(value, list):
        fail(path, "expected array")
    return value


def unique(values, path):
    if len(set(values)) != len(values):
        fail(path, "duplicate identity")


def strings(value, path):
    for i, item in enumerate(array(value, path)):
        string(item, f"{path}[{i}]")


def type_parameters(value, path):
    for i, item in enumerate(array(value, path)):
        loc = f"{path}[{i}]"
        fields(item, {"name", "bound"}, set(), loc)
        string(item["name"], loc + ".name")
        string(item["bound"], loc + ".bound", nullable=True)
    unique([p["name"] for p in value], path)


def parameters(value, path):
    for i, item in enumerate(array(value, path)):
        loc = f"{path}[{i}]"
        fields(item, {"name", "type", "kind"}, {"covariant", "default"}, loc)
        # Analyzer may omit a positional parameter name in some declarations.
        string(item["name"], loc + ".name", nullable=True, empty=True)
        string(item["type"], loc + ".type")
        kind = item["kind"]
        if not isinstance(kind, str) or kind not in PARAMETER_KINDS:
            fail(loc, "unknown parameter kind")
        if kind.endswith("Named"):
            string(item["name"], loc + ".name")
        if kind.startswith("optional"):
            if "default" not in item:
                fail(loc, "optional parameter missing generated default")
            string(item["default"], loc + ".default", empty=True)
        elif "default" in item:
            fail(loc, "required parameter has default")
        if "covariant" in item:
            boolean(item["covariant"], loc + ".covariant")
    unique([p["name"] for p in value if p["kind"].endswith("Named")], path)
    kinds = [p["kind"] for p in value]
    if any(k.endswith("Named") for k in kinds) and "optionalPositional" in kinds:
        fail(path, "mixed named and optional positional parameters")
    seen_optional_or_named = False
    for kind in kinds:
        if kind != "requiredPositional":
            seen_optional_or_named = True
        elif seen_optional_or_named:
            fail(path, "required positional parameter after optional or named parameters")


def node(value, path, *, top=False, representation=False):
    if not isinstance(value, dict):
        fail(path, "expected declaration")
    kind = value.get("kind")
    allowed = TOP_LEVEL if top else ({"representation"} if representation else MEMBERS)
    if not isinstance(kind, str) or kind not in allowed:
        fail(path, f"unsupported kind {kind!r}")
    required = {"kind", "name"} | ({"definedIn"} if top else set())
    optional = {"deprecated"}
    flags = {"deprecated"}
    if kind in CALLABLES:
        required |= {"typeParameters", "parameters", "returnType"}
        optional |= {"static", "abstract", "external", "operator"}
        flags |= optional
        if kind == "constructor":
            required |= {"const", "factory"}
            flags |= {"const", "factory"}
    elif kind in VARIABLES:
        required |= {"type", "readable", "writable"}
        optional |= {"static", "const", "final", "late", "abstract", "covariant", "constant"}
        flags |= (optional - {"constant"}) | {"readable", "writable"}
    elif kind == "typedef":
        required |= {"typeParameters", "aliasedType"}
    elif kind in INSTANCES:
        required |= {"typeParameters", "members"}
        if kind == "class":
            required |= CLASS_FLAGS
            flags |= CLASS_FLAGS
        if kind in INTERFACES:
            required |= {"supertype", "mixins", "interfaces"}
        if kind == "mixin":
            required |= {"base", "on"}
            flags.add("base")
        if kind == "extension":
            required.add("on")
        if kind == "extensionType":
            required.add("representation")
        if kind == "enum":
            required.add("enumOrder")
    fields(value, required, optional, path)
    string(value["name"], path + ".name", empty=(kind == "constructor"))
    if top:
        string(value["definedIn"], path + ".definedIn")
    for flag in flags & value.keys():
        boolean(value[flag], path + "." + flag)
    for key in {"type", "returnType", "aliasedType", "constant"} & value.keys():
        string(value[key], path + "." + key, empty=(key == "constant"))
    if "typeParameters" in value:
        type_parameters(value["typeParameters"], path + ".typeParameters")
    if "parameters" in value:
        parameters(value["parameters"], path + ".parameters")
    if kind in INTERFACES:
        string(value["supertype"], path + ".supertype", nullable=True)
        strings(value["mixins"], path + ".mixins")
        strings(value["interfaces"], path + ".interfaces")
    if kind == "mixin":
        strings(value["on"], path + ".on")
    elif kind == "extension":
        string(value["on"], path + ".on")
    if kind == "extensionType":
        node(value["representation"], path + ".representation", representation=True)
    if kind in INSTANCES:
        members = array(value["members"], path + ".members")
        for i, member in enumerate(members):
            node(member, f"{path}.members[{i}]")
        unique([(m["kind"], m["name"]) for m in members], path + ".members")
    if kind == "enum":
        order = value["enumOrder"]
        strings(order, path + ".enumOrder")
        unique(order, path + ".enumOrder")
        constants = {m["name"] for m in value["members"] if m["kind"] == "enumConstant"}
        if set(order) != constants:
            fail(path, "enumOrder does not match enumConstant members")


def validate(value):
    fields(value, {"schemaVersion", "dartSdk", "analyzer", "libraries"}, set(), "$")
    if type(value["schemaVersion"]) is not int or value["schemaVersion"] != 1:
        fail("$.schemaVersion", "only generated schema v1 is supported")
    for key in ("dartSdk", "analyzer"):
        string(value[key], "$." + key)
    libraries = value["libraries"]
    if not isinstance(libraries, dict) or not libraries:
        fail("$.libraries", "expected nonempty library map")
    for library, declarations in libraries.items():
        string(library, "$.libraries key")
        if not isinstance(declarations, dict):
            fail(library, "expected declaration map")
        for name, declaration in declarations.items():
            string(name, library + " export key")
            node(declaration, f"{library}::{name}", top=True)


def unique_json_object(pairs):
    result = {}
    for key, value in pairs:
        if key in result:
            raise SnapshotError(f"duplicate JSON key: {key!r}")
        result[key] = value
    return result


def load(path):
    raw = Path(path).read_bytes()
    try:
        value = json.loads(raw.decode("utf-8"), object_pairs_hook=unique_json_object)
        validate(value)
    except (ValueError, UnicodeError) as exc:
        raise SnapshotError(f"{path}: {exc}") from exc
    return value, hashlib.sha256(raw).hexdigest()


class Review:
    def __init__(self):
        self.changes = []

    def add(self, category, location, before, after, reason):
        self.changes.append({
            "category": category,
            "location": location,
            "before": before,
            "after": after,
            "reason": reason,
        })

    def compare_parameters(self, old, new, location, *,
                           constructor, metadata_same, implementer):
        before = old["parameters"]
        after = new["parameters"]
        if before == after:
            return
        named = lambda p: p["kind"].endswith("Named")
        # Positional parameters are ordered; do not match renamed/reordered
        # positional slots by name. Existing named parameters match by name.
        bp = [p for p in before if not named(p)]
        ap = [p for p in after if not named(p)]
        bn = {p["name"]: p for p in before if named(p)}
        an = {p["name"]: p for p in after if named(p)}
        added = sorted(an.keys() - bn.keys())
        removed = sorted(bn.keys() - an.keys())
        unchanged_existing = (
            bp == ap
            and not removed
            and all(bn[k] == an[k] for k in bn)
            and [p for p in after if not (named(p) and p["name"] in added)] == before
        )
        # Only this narrow case gets the additive-constructor label.
        # This is not proof of compatibility (tear-offs/default behavior).
        if (constructor and metadata_same and unchanged_existing and added
                and all(an[k]["kind"] == "optionalNamed" for k in added)):
            self.add("additive_constructor_optional_named", location, before, after,
                     "Existing constructor metadata and ordered parameters unchanged; "
                     "new optional named parameters only. Review tear-offs, defaults and behavior.")
            return

        def compare_slot(a, b, slot):
            nondefault_a = {k: v for k, v in a.items() if k != "default"}
            nondefault_b = {k: v for k, v in b.items() if k != "default"}
            if nondefault_a != nondefault_b:
                self.add("existing_signature_hazard", slot, a, b,
                         "Existing parameter name/type/kind/covariance changed.")
            if a.get("default") != b.get("default"):
                self.add("default_value_hazard", slot, a.get("default"), b.get("default"),
                         "Generated default expression changed; behavior needs review.")

        for i, (a, b) in enumerate(zip(bp, ap)):
            compare_slot(a, b, f"{location}.positional[{i}]")
        if len(bp) != len(ap):
            self.add("existing_signature_hazard", location + ".positional", bp, ap,
                     "Positional arity changed; ordered call sites and function types need review.")
        for name in sorted(bn.keys() & an.keys()):
            compare_slot(bn[name], an[name], f"{location}.named[{name}]")
        for name in removed:
            self.add("parameter_removal_hazard", f"{location}.named[{name}]", bn[name], None,
                     "Existing named argument removed or renamed.")
        for name in added:
            category = (
                "existing_signature_hazard" if an[name]["kind"] == "requiredNamed"
                else "implementer_hazard" if implementer
                else "signature_addition_review"
            )
            self.add(category, f"{location}.named[{name}]", None, an[name],
                     "Parameter addition outside the isolated optional-constructor case; "
                     "function types and overrides need review.")
        old_order = [p["name"] for p in before if named(p) and p["name"] in an]
        new_order = [p["name"] for p in after if named(p) and p["name"] in bn]
        if old_order != new_order:
            self.add("parameter_order_review", location, old_order, new_order,
                     "Existing named parameter declaration order changed.")
        # Even an unusual sequence change not represented above must be surfaced.
        if not added and not removed and bp == ap and bn == an and old_order == new_order:
            self.add("parameter_order_review", location, before, after,
                     "Parameter sequence changed.")

    def compare_node(self, old, new, location, *, implementer=False):
        if old["kind"] != new["kind"]:
            self.add("declaration_kind_hazard", location, old, new,
                     "Exported declaration kind changed.")
            return
        kind = old["kind"]
        skip = {"members", "parameters"}
        metadata_same = all(old.get(k) == new.get(k) for k in
                            (old.keys() | new.keys()) - {"parameters", "members"})
        for key in sorted((old.keys() | new.keys()) - skip):
            a, b = old.get(key), new.get(key)
            if (key in old) == (key in new) and a == b:
                continue
            if key == "enumOrder":
                category = "enum_exhaustiveness_index_hazard"
                reason = "Enum values/order changed; exhaustive switches and .index may change."
            elif key == "constant":
                category = "constant_value_hazard"
                reason = "Generated constant expression changed."
            elif key == "deprecated":
                category = "deprecation_review"
                reason = "Deprecation metadata changed."
            elif key == "definedIn":
                category = "defining_library_hazard"
                reason = "Defining library changed; nominal identity and imports need review."
            elif key in {"supertype", "mixins", "interfaces", "on"} | CLASS_FLAGS:
                category = "hierarchy_modifier_hazard"
                reason = "Hierarchy/constraint/modifier changed; extension and implementation need review."
            else:
                category = "existing_signature_hazard"
                reason = "Existing generated signature or declaration metadata changed."
            self.add(category, f"{location}.{key}", a, b, reason)
        if kind in CALLABLES:
            self.compare_parameters(old, new, location,
                                    constructor=kind == "constructor",
                                    metadata_same=metadata_same,
                                    implementer=implementer)
        if kind in INSTANCES:
            self.compare_members(old, new, location)

    def compare_members(self, old, new, location):
        key = lambda m: (m["kind"], m["name"])
        before = {key(m): m for m in old["members"]}
        after = {key(m): m for m in new["members"]}
        for k in sorted(before.keys() | after.keys()):
            member_kind, name = k
            loc = f"{location}/{member_kind}:{name or '<unnamed>'}"
            a, b = before.get(k), after.get(k)
            if b is None:
                self.add("member_removal_hazard", loc, a, None,
                         "Existing member removed or changed kind/name.")
            elif a is None:
                if member_kind == "enumConstant":
                    category = "enum_exhaustiveness_index_hazard"
                    reason = "Enum constant added; exhaustive switches require review."
                elif member_kind == "constructor":
                    category = "constructor_addition_review"
                    reason = "New constructor; review name conflicts and callable behavior."
                elif not b.get("static") and old["kind"] in INTERFACES:
                    category = "implementer_hazard"
                    reason = ("New instance member can affect external implementers, "
                              "subclasses or overrides; review class modifiers and clients.")
                else:
                    category = "member_addition_review"
                    reason = "New member; review name resolution and potential conflicts."
                self.add(category, loc, None, b, reason)
            else:
                self.compare_node(
                    a, b, loc,
                    implementer=(old["kind"] in INTERFACES
                                 and member_kind != "constructor"
                                 and not a.get("static")),
                )


def compare(before, after):
    validate(before)
    validate(after)
    review = Review()
    for key in ("dartSdk", "analyzer"):
        if before[key] != after[key]:
            review.add("toolchain_review", "$." + key, before[key], after[key],
                       "Generator environment changed; compare with matching pinned tools.")
    old = before["libraries"]
    new = after["libraries"]
    for library in sorted(old.keys() | new.keys()):
        if library not in new:
            review.add("library_removal_hazard", library, old[library], None,
                       "Public entrypoint removed.")
            continue
        if library not in old:
            review.add("library_addition_review", library, None, new[library],
                       "New public entrypoint.")
            continue
        for name in sorted(old[library].keys() | new[library].keys()):
            a, b = old[library].get(name), new[library].get(name)
            loc = f"{library}::{name}"
            if b is None:
                review.add("export_removal_hazard", loc, a, None,
                           "Existing exported name removed.")
            elif a is None:
                review.add("export_addition_review", loc, None, b,
                           "New export can conflict with other imports.")
            else:
                review.compare_node(a, b, loc)
    return review.changes


def main(argv=None):
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("baseline", type=Path, help="existing generated schema v1 JSON")
    parser.add_argument("candidate", type=Path, help="future generated schema v1 JSON")
    args = parser.parse_args(argv)
    try:
        before, before_hash = load(args.baseline)
        after, after_hash = load(args.candidate)
        changes = compare(before, after)
    except (OSError, SnapshotError) as exc:
        print(f"API delta review unavailable: {exc}", file=sys.stderr)
        return 2
    report = {
        "reportVersion": 1,
        "snapshotSchemaVersion": 1,
        "baselineSha256": before_hash,
        "candidateSha256": after_hash,
        "status": "review_required" if changes else "no_observed_schema_delta",
        "compatibility": "not_determined",
        "counts": dict(sorted(Counter(c["category"] for c in changes).items())),
        "changes": changes,
    }
    print(json.dumps(report, indent=2, ensure_ascii=True, sort_keys=True))
    return 1 if changes else 0


if __name__ == "__main__":
    sys.exit(main())
