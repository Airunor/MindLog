# MindLog Versioning

Windows release folders live under:

```text
dist/windows
```

Use one folder per product version:

- First version: `dist/windows/第一版`
- Second version: `dist/windows/第二版`
- Third version: `dist/windows/第三版`

Future development for a new version should place that version's generated
Windows release files in its matching folder. For example, second-version
updates go in `dist/windows/第二版`; third-version updates go in
`dist/windows/第三版`.

Iteration tooling is maintained in a separate repository. Keep this repository
focused on MindLog application code and versioned MindLog release artifacts.
