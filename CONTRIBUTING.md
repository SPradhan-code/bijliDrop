# Contributing to BijliDrop

Thank you for contributing to BijliDrop!

## Principles

1. Follow the approved [SRS](docs/SRS.md) as the source of truth. Do not add unapproved product features.
2. Keep code modular, readable, and strictly separated by platform where native APIs are required.
3. Avoid unnecessary dependencies. Explain why any new package is required before adding it.
4. Never commit secrets, keystores, private keys, API keys, or certificates.
5. Never submit placeholder implementations presented as completed functionality.

## Workflow

1. Create a feature or fix branch from `main`.
2. Keep changes focused and small.
3. Before opening a pull request, run:
   ```bash
   flutter analyze
   flutter test
   ```
4. Report exactly what passed, failed, or could not be tested on your platform (e.g., iOS on Windows).
5. Open a pull request using the repository PR template.

## Versioning

BijliDrop follows [Semantic Versioning](https://semver.org/): `MAJOR.MINOR.PATCH`.
