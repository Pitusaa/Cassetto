# Releasing Cassetto

1. Set the version in `Sources/CassettoCore/CassettoVersion.swift`. The app, the CLI, and the release check all read it from there.
2. Merge to `main` and wait for CI to pass.
3. Push a matching tag:

   ```bash
   git tag v0.1.0
   git push origin v0.1.0
   ```

   The `Release` workflow tests, builds a universal app, and creates a **draft** GitHub release with `Cassetto.app`, the `cassetto` binary, and `SHA256SUMS`.
4. Review the draft and publish it.
5. Add the stable version to `Formula/cassetto.rb`, above `license`, and merge it:

   ```ruby
   url "https://github.com/Pitusaa/Cassetto/archive/refs/tags/v0.1.0.tar.gz"
   sha256 "<output of: curl -fsSL URL | shasum -a 256>"
   ```

   Until then, Homebrew can only install the latest `main` with `--HEAD`.

## Signing

Release builds are signed ad hoc and are not notarized, so macOS blocks the first launch of a downloaded copy. Notarizing needs a Developer ID Application certificate from the Apple Developer Program. A Homebrew Cask has the same limit, which is why Cassetto ships a formula that builds from source: apps built on the user's own Mac are not blocked.
