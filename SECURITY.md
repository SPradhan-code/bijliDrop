# Security Policy

## Supported Versions

BijliDrop is currently in pre-`1.0.0` development. Security fixes are applied directly to `main`.

## Reporting a Vulnerability

Please **do not** open a public GitHub issue for security vulnerabilities.

Instead, report vulnerabilities privately through GitHub Security Advisories on the repository or contact the project owner directly with:

- A clear description of the vulnerability and potential impact.
- Steps to reproduce or a proof of concept.
- Affected platforms and versions.

## Security Practices

- All file transfers must use authenticated end-to-end encryption.
- File integrity is verified using SHA-256 checksums.
- Pairing codes are short-lived and expire automatically.
- Receivers must explicitly approve incoming transfers (unless the sender is explicitly trusted by the user).
- Never commit signing keys, keystores, passwords, certificates, or tokens to version control.
- CI/CD signing credentials must be stored exclusively in GitHub Actions Secrets.
