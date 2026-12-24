# Read-only semantic API delta review

Compare two **already generated** schema-v1 snapshots, from the repository
root, using Python 3 (standard library only):

```powershell
python -B tool/api_snapshot/semantic_delta.py docs/public-api-snapshot.json D:/review/new-public-api-snapshot.json
```

The second path is an example: use the actual future generated snapshot,
not a hand-edited version of the baseline. Generate the candidate separately
in the existing isolated snapshot workflow. This reviewer neither invokes
the Dart generator nor writes either input. Do not run the generator's
`--write` against the accepted baseline to obtain a candidate.

The JSON report on standard output includes input-byte SHA-256 digests,
per-category counts, entrypoint-qualified locations, before/after evidence,
and reasons. Identical exported declarations in separate entrypoints are
reviewed separately because export visibility is part of the API. Output
ordering is deterministic for identical inputs. Redirect the report to a
separate path if desired; never redirect it to either input snapshot.

Exit codes:

| Code | Meaning |
| --- | --- |
| 0 | No observed schema delta. Not a compatibility certification. |
| 1 | Delta found, human review required (including additive changes). |
| 2 | Unreadable, malformed, unsupported schema, or invalid CLI usage. No usable review. |

The report always sets `compatibility: "not_determined"`. No command
automatically approves an API change, updates the accepted baseline,
assigns a semantic version, or overrides the existing exact snapshot gate.

## Review categories

- `additive_constructor_optional_named` is deliberately narrow: same
  existing constructor metadata, positional order, named argument records
  and their relative order, with only new optional named parameters.
  Existing default expressions, types, kinds, covariance, return type,
  const/factory flags and other metadata must be unchanged. Even this
  category requires review of defaults, tear-offs and behavior.
- `implementer_hazard` covers new nonstatic instance members of interface
  declarations and optional named additions to existing instance
  callables. This is conservative even for restricted class modifiers;
  review actual permitted clients rather than assuming a break or safety.
- `existing_signature_hazard`, `parameter_removal_hazard`,
  `member_removal_hazard`, `export_removal_hazard`,
  `library_removal_hazard` and `declaration_kind_hazard` identify
  changes to existing API contracts or missing names/slots.
- `default_value_hazard` and `constant_value_hazard` compare generated
  source expressions literally. A change can alter behavior even if
  ordinary call sites compile.
- `enum_exhaustiveness_index_hazard` identifies enum declaration order
  changes and new constants. Removed constants also receive the member
  removal record. Enum order and member changes may deliberately produce
  multiple findings for the same declaration.
- `hierarchy_modifier_hazard` and `defining_library_hazard` expose
  hierarchy, constraints, modifiers, and library-identity changes.
- Other review categories expose new exports/entrypoints/constructors/
  static or extension members, nonisolated signature additions, named
  parameter ordering, deprecation and toolchain changes.

Existing named arguments are matched by name, positional arguments by
ordered slot, members by kind and name, and exports by entrypoint and
namespace key. The comparator does not silently reconcile a removed
field with a newly declared getter or a moved/renamed member. It rejects
unknown schema versions/fields/kinds, missing required schema fields,
malformed parameter records and duplicate JSON or member identities.
Unordered JSON object keys and member-array ordering are not API changes;
enum order and other ordered schema arrays remain observable.

## Limits and validation

This tool reviews generated records, not Dart source compatibility.
Schema v1 records resolved type display strings, declared members and
source expressions, not every inherited member, full nominal type identity,
evaluated/transitive constants, runtime behavior or downstream overrides.
An unchanged snapshot is not proof of semantic equivalence. In particular,
optional constructor additions plus new instance fields can produce both
additive and implementer findings; do not dismiss the latter. Use the
actual pinned analyzer, clean consumer tests and targeted implementer/
tear-off tests before approving a new baseline.

Lightweight tests:

```powershell
python -B -m unittest discover -s tool/api_snapshot -p test_semantic_delta.py -v
```

Tests include the actual checked-in generated baseline, its self-comparison,
and isolated synthetic in-memory edits to real declaration records.
Synthetic mutations and small fixture snapshots are reviewer regression
evidence only, not generated candidate snapshots or runtime acceptance.
