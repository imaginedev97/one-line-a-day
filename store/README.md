# Play Store graphics

| File | Where it goes in the Play Console |
|---|---|
| `icon-512.png` | Store listing › App icon (512 × 512) |
| `feature-graphic-1024x500.png` | Store listing › Feature graphic |
| `screenshot-1…6-*.png` | Store listing › Phone screenshots (1080 × 1920), in this order |

The screenshots are real screens from the app, captured automatically on the
Android emulator during each test run (see `ci/emulator_test.sh`, saved to the
`test-results` branch under `store/`), then framed and captioned by
`make_store_graphics.py`.
