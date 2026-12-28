# Popup, menu and select migration (Flutter 3.50.4)

The Liquid package draws and lays out its own popup rows. Use `package:flutter/widgets.dart` and `package:droplets_ui/widgets.dart`; a normal `WidgetsApp` with a Navigator/Overlay is sufficient. MaterialApp clients can keep their existing app shell. Liquid does not add a Material ancestor or install Material localizations behind your back.

## Public API changes

| Previously supplied by the Material UI package | Use instead |
| --- | --- |
| `PopupMenuEntry<T>`, `PopupMenuItem<T>`, `CheckedPopupMenuItem<T>`, `PopupMenuDivider` | `DropletPopupMenuEntry<T>`, `DropletPopupMenuItem<T>`, `DropletCheckedPopupMenuItem<T>`, `DropletPopupMenuDivider` |
| `PopupMenuPosition` | `DropletPopupMenuPosition.over` or `.under` |
| `DropdownMenuEntry<T>`, `DropdownMenuCloseBehavior` | `DropletDropdownMenuEntry<T>`, `DropletDropdownMenuCloseBehavior` |
| `FilterCallback<T>`, `SearchCallback<T>` | `DropletDropdownFilter<T>`, `DropletDropdownSearch<T>` |
| `MenuItemButton`, `SubmenuButton` | `DropletMenuItemButton`, `DropletSubmenuButton` |
| `MenuStyle`, `ButtonStyle`, `InputDecorationThemeData` | `DropletMenuStyle`, `DropletButtonStyle`, `DropletInputDecoration` |
| `MenuAnchorChildBuilder` | `RawMenuAnchorChildBuilder` from Flutter Widgets |

`DropletMenuStyle` is not a typedef for Material MenuStyle. Supply directional alignment/constraints directly, and style optical anchored panels via their existing `material`, `shape` and `padding` parameters. A custom dropdown panel accepts a background color, shape, padding and elevation. Row styles continue to accept widget-state properties. Existing widget controllers (`MenuController`, `FocusNode`, `TextEditingController`) remain owned by the caller when supplied.

```dart
DropletPopupMenuButton<String>(
  tooltip: 'File actions',
  position: DropletPopupMenuPosition.under,
  onSelected: selectAction,
  itemBuilder: (_) => const [
    DropletPopupMenuItem(value: 'save', child: Text('Save')),
    DropletPopupMenuDivider(),
    DropletPopupMenuItem(value: 'delete', enabled: false, child: Text('Delete')),
  ],
  child: const Text('Actions'),
)
```

Use `alignment: Alignment.center` for a panel that grows around the measured trigger rather than guessing an offset. With `position: DropletPopupMenuPosition.under`, the same alignment centers the panel horizontally and `offset: Offset(0, 12)` supplies a 12 px gap. Without an explicit alignment the route retains edge-aware placement.

A typed popup pushes a `PopupRoute<T>` onto the selected Navigator. A disabled row cannot select; cancel, Escape and system back do not invoke the typed selection. On dismissal the launcher regains focus. A custom `DropletPopupMenuEntry<T>` supplies its layout height and represents predicate, and may pop the typed Navigator result itself. Provide `DropletOverlayLabels` for a translated dismiss announcement.

For menus/popovers, a Widgets `RawMenuAnchor` owns the nested menu tree. Focus traversal, outside tap, Escape, scrolling, directionality and row selection operate on the **real** widgets. The glass painter is decorative and does not intercept taps. A `DropletMenuItemButton(closeOnActivate: false)` leaves the tree open for a locally managed setting; a normal action closes the root. Provide a `childFocusNode` for an externally built menu launcher if focus should return there after keyboard dismissal.

For selects, use `selectOnly: true` to avoid creating an editor or summoning an IME. Arrows advance across enabled entries; Enter applies the highlighted value; Escape closes without committing it. Leave `selectOnly` off for a real `EditableText` with optional filter/search, controller and restoration. An optical unfold requires an eligible source/shape and available motion; the regular readable panel is the fallback.

## Reproduce behavior and visuals

- Package: run `flutter test test/widgets_popup_route_test.dart test/widgets_dropdown_contract_test.dart test/liquid_anchored_unfold_test.dart test/liquid_navigation_controls_test.dart test/liquid_accessible_motion_test.dart` in `pkg/droplets_ui`.
- The `example/integration_test` suites for native popup unfold, native popup foreground, stretch rewind, grouped transfer and nested radial optics exercise real rendered states. They are different evidence from headless widget tests.
- The React optical reference is pinned to `bilalgursen/liquid-glass@54339a38`. Compare the **same theme, control and phase** (idle/opening/open/closing) from the paired reference/Flutter gallery harness. A green interaction test, a shader-oracle match, or a still screenshot does not demonstrate pixel equivalence, physical mobile behavior or release acceptance.
