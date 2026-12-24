# ADR 0002 — Flutter 3.50 SDK and API conventions

Status: accepted for experiments, 2026-12-08.

Local SDK: Flutter stable 3.50.0, Dart 3.14.0, framework
ab2912035e160d9cad6306df307576da6128ebdb, engine
371f77202a73e8dff57a8b3bff75bca55c090aee.

The SDK-generated example uses material_ui ^1.1.0; analyzer reports
flutter/material.dart deprecated after 3.47. The PRD's Material import
examples need updating when tested. Use widgets.dart for framework-only
primitives, current material_ui for Material-specific controls and examples.
Do not add Material as a runtime dependency for primitive-only code.

Public package development name is liquid_ui, repository directory
liquidglass_ui. No public registry publication or compatibility promise.
Keep a conventional nested Flutter package/example until the engine boundaries
are verified; introduce a workspace when independent engine packages are needed.
