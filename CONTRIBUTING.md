# Contributing

Use GitHub issues for bugs and proposals. Include the MultiArray version,
`swift --version`, your OS and architecture, and a small reproducer. For
performance reports, include the workload, build configuration and baseline.
Report suspected vulnerabilities privately. [Security policy](SECURITY.md)

Keep pull requests focused. Update tests when behaviour changes and update the
DocC guides when usage changes. Use Australian English in prose and American
English for Swift identifiers. [Swift API Design Guidelines](https://www.swift.org/documentation/api-design-guidelines/)

## Validation

```sh
scripts/preflight.sh
scripts/check-linux.sh tests codegen consumers docs
scripts/check-linux.sh asan
scripts/check-linux.sh --configuration release tsan
```

`check-linux.sh` uses the installed toolchain on Linux and Podman on macOS.
On macOS, `--swift 6.4.3` selects the Noble container for that version.
Run `scripts/check-linux.sh --help` for scratch paths, logs and test filters.
`scripts/check-macos.sh` runs preflight and native macOS tests.

The AddressSanitizer script skips the compiler subprocess tests because
Foundation's `Process.run()` leaks bookkeeping under that configuration.
The ThreadSanitizer job runs the full suite.

`scripts/build-docs.sh` compiles the examples and builds the DocC catalogue.
On macOS, it uses Xcode to extract snippet symbols and Podman for the Linux
build. Add `--serve` to preview the catalogue locally.

## Check release compatibility

Compare the working tree with the previous release tag before a minor or patch
release.

```sh
scripts/check-api-compatibility.sh 3.0.0
```

This uses SwiftPM's API comparison tool for the `MultiArray` library product.
Keep the baseline tag available locally. Review changes to behaviour, data
formats and macro expansions separately.
