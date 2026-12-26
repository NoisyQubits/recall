# Packaging

```zsh
zsh packaging/package.zsh
```

creates `dist/recall-<version>.tar.gz` and its `.sha256` file. The version comes
from `RECALL_VERSION` in `recall.plugin.zsh`. The script loads the packaged copy
in a clean shell and checks its defaults before writing the archive.

To test the packaged copy rather than the checkout:

```zsh
tar -xzf dist/recall-0.3.0.tar.gz
cd recall-0.3.0
zsh tests/run.zsh
```

## Releasing

1. Update `RECALL_VERSION` and `CHANGELOG.md`, commit, and tag `v<version>`.
2. Attach both files from `dist/` to the GitHub release.
3. Set the new `url` and `sha256` in the `noisyqubits/homebrew-noisyqubits` formula.
