# Fidelity follow-up · 2026-12-28

The upstream head was checked again and remains 64e81488d06060c6e5d3a4625a25d8fcf31afc0b. This pass focuses on the six newly added examples and independently measures their original React and Flutter implementations.

DeepSeek Flash implements the component and performance work. Independent Helium reviews challenge the source match and measurement validity. The initial review found missing state coverage, omitted faint glass/shadow pixels in the image mask, the wrong dark frosted family and a vertical Carousel blur-axis error. The implementation work addresses these findings and records the unresolved ones.

The older Tabs examples now use the public DropletAnimatedCounter, matching the source's composition with its shipped Counter. DropletCard now selects the current frosted default and its size-dependent control-to-panel shadow. Its explicitly selected radial profile is DropletCard.liquidMaterial(brightness). Dialog's radial material remains explicit. This intentionally removes the older DropletCard.referenceMaterial name without a deprecated alias.

Four new Card tests verify light/dark defaults, explicit radial appearance, and local/inherited material precedence. Additional per-component measurements, source equations and test results are recorded alongside this report. Browser captures and rendering costs will be added after the implementations are frozen.

A metric is described as measured only if produced by an executable observation. Source constants are marked as source-derived. Device energy use, physical-phone frame timing and GPU/external memory are unavailable in the current environment and will not be inferred from JavaScript heap size or fake-clock frame counts.
