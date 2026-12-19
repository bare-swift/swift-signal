# Changelog

All notable changes to this package are documented here. The format follows [Keep a Changelog](https://keepachangelog.com/en/1.1.0/), and the package uses [Semantic Versioning](https://semver.org/).

## [Unreleased]

## [0.1.0] - 2026-12-19

### Added

- `Signals`: an `AsyncSequence` of delivered signals, with `add`, `remove`, `registered`, `next()` and `close()`. A port of `async-signal` 0.2.15 (RFC-0049).
- `Signal`: the 29 signals `async-signal` names, with the platform's signal numbers as raw values.
- `SignalError`, a non-frozen error enum.
- `CSignal`: the C signal handler and listener table, following `signal-hook-registry` 1.4.9 (chaining to the previous handler; forbidden signals).
