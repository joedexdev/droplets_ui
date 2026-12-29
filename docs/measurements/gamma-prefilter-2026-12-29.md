# Shared gamma-aware frost cache — 2026-12-29

The default prefiltered frost path previously blurred linear RGB while the reference applies a profile gamma before averaging. Full explicit/live face shaders had the gamma law, so testing those alone missed the production cache mismatch.

The shared cache now keys on source image, quarter-texel sigma, output divisor and gamma. On a miss it draws straight RGB raised to the profile power into a bounded intermediate texture, applies the existing separable Gaussian, and retains that encoded blurred image. Each face decodes its sampled straight RGB with the reciprocal gamma before tone mapping. Alpha stays premultiplied in both images. Legacy renderers and gamma 1 use the original path.

The additional power pass happens once per cache entry. Surface fragments keep one blurred texture read in the face interior; rim spill uses a bounded number of samples from the already blurred texture. There is one temporary encoded image in addition to the retained blur output. The existing byte ceiling applies to retained output, as it did before; it is not a total GPU memory ceiling. Intermediate images, shaders and pictures are disposed after recording. Program loading completes before prefiltered surface programs become ready, and failed loading can retry.

Tests use a black/white boundary and verify decoded centre intensity for gamma 0.8 < 1 < 1.4, reuse of identical gamma leases, separation of differing gamma leases, alpha preservation, and rejection of invalid powers. Face tests additionally exercise the actual default prefiltered shader and fallback handling. A missing blur image uses decode gamma 1, avoiding inverse power on the raw source.

Residual: the cache uses a separable downsampled Gaussian while the reference uses mip-assisted finite taps. Finite kernel/downsampling and 8-bit intermediate quantization can still differ at sharp edges. This change does not claim pixel identity or a measured speedup. Phone and browser profile measurements are reported separately.
