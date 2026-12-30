# Enabled editor semantics

Flutter RenderEditable leaves its enabled-state flag unset. The pinned Flutter Web semantics engine treats an unset flag as disabled. DropletEditableText now follows DropletTextField and Flutter TextField by wrapping its editor child in Semantics(enabled: true). Read-only state continues to come from EditableText.

The regression test verifies an external label, redundant explicit enabled state, read-only behavior and a separate clear button. A redundant enabled flag around DropletEditableText splits semantics nodes, so the Input demo leaves that flag to the component. Select Search uses raw EditableText and declares the flag itself. Real browser typing passes on desktop and mobile; no disabled-editor pointer proxy or synthetic state change is accepted.
