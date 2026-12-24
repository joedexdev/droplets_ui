# Documentation typefaces

The pinned upstream docs (`54339a38f2c8df4fd52243ece1e813cc4eeeaa86`,
`src/routes/__root.tsx` and `src/styles.css`) specify Geist, Geist Mono and
Cal Sans. The example bundles local font files so these families do not
depend on a runtime Google Fonts request. The library has no new font
dependency. This is a family-level match, not proof that the original
deployment served byte-identical historical font versions.

Source: https://github.com/google/fonts/tree/1179807583d55291a13604e30b6affd988d08bb4/ofl

| Local file | Pinned source (under `ofl/`) | SHA-256 |
| --- | --- | --- |
| Geist.ttf | `geist/Geist[wght].ttf` | `73894e0448cae90a92b6c2f8732b7bb9acb7b94c418bff559dad4a18e1de9659` |
| GeistMono.ttf | `geistmono/GeistMono[wght].ttf` | `d00e590b8eb3a59acc329b2d044fd143ae935090b7da33199ebee27cc7de8196` |
| CalSans.ttf | `calsans/CalSans[GEOM,SHRP,opsz,wght].ttf` | `d6d89f5501e22d9bb7ad7b72870e3eac7458b95852625e8de29820c0a6aa5ae5` |

Unmodified font bytes; the local names are asset names, not a renamed font
family. Each corresponding `*-OFL.txt` preserves its upstream copyright
and SIL Open Font License 1.1. The example also registers those licenses in
Flutter's LicenseRegistry. Verify the SHA-256 values before replacement.
