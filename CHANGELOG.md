# Changelog

## [0.1.13](https://github.com/matt-riley/laps/compare/v0.1.12...v0.1.13) (2026-12-27)


### Bug Fixes

* attribute read impact by replay sequence ([#21](https://github.com/matt-riley/laps/issues/21)) ([3981e5d](https://github.com/matt-riley/laps/commit/3981e5dc96e67fed7aa877719a7c7d098754ebc1))
* compare session starts and recurrence dates in UTC ([#25](https://github.com/matt-riley/laps/issues/25)) ([add213f](https://github.com/matt-riley/laps/commit/add213f20a99814e84b65032b775c96d2bc46cbb))
* exclude shell output placeholders in Claude and OpenCode ([#27](https://github.com/matt-riley/laps/issues/27)) ([6ef34f2](https://github.com/matt-riley/laps/commit/6ef34f29cfffd09146e31679a2111b9756d1469e))
* keep OpenCode WAL sidecars read-only ([#26](https://github.com/matt-riley/laps/issues/26)) ([64ff2f4](https://github.com/matt-riley/laps/commit/64ff2f41e6bd62837d0032a4b9f9bf354980a13b))
* make ranked session IDs usable with explain ([#20](https://github.com/matt-riley/laps/issues/20)) ([7b5af4e](https://github.com/matt-riley/laps/commit/7b5af4e146fc02e2cac1ad5f1e93bcdfc9bb19a8))
* report incomplete Pi telemetry and exclude flagged previews ([#23](https://github.com/matt-riley/laps/issues/23)) ([e5265db](https://github.com/matt-riley/laps/commit/e5265db2c19c3fc7bf0511d93747970acf4ae2b0))


### Performance Improvements

* bound read rankings by the requested row count ([#22](https://github.com/matt-riley/laps/issues/22)) ([62df21f](https://github.com/matt-riley/laps/commit/62df21f6fc5d275fc1da47ed1d344c612d6a808f))
* expire failed commands after the retry window ([#24](https://github.com/matt-riley/laps/issues/24)) ([17afa7a](https://github.com/matt-riley/laps/commit/17afa7a409e2731c2af24aa07e01c02dd99d633b))

## [0.1.12](https://github.com/matt-riley/laps/compare/v0.1.11...v0.1.12) (2026-12-27)


### Performance Improvements

* scan session logs in parallel ([#15](https://github.com/matt-riley/laps/issues/15)) ([25320cf](https://github.com/matt-riley/laps/commit/25320cf4327b9f64bb8be742d91ab264beaf2daa))

## [0.1.11](https://github.com/matt-riley/laps/compare/v0.1.10...v0.1.11) (2026-12-27)


### Features

* measure nested Pi Codemode repeats with session-scoped fingerprints ([9666a29](https://github.com/matt-riley/laps/commit/9666a2919a873dd48f62cc5fa7e1532bd674f81f))

## [0.1.10](https://github.com/matt-riley/laps/compare/v0.1.9...v0.1.10) (2026-12-27)


### Features

* diagnose tool output coverage and compare session history across periods ([1f6a79c](https://github.com/matt-riley/laps/commit/1f6a79c76d200150ed7c17e3e6e48093701b0e91))


### Bug Fixes

* use singular labels for single gaps in coverage reports ([3e5e3d0](https://github.com/matt-riley/laps/commit/3e5e3d0d253d8281149d28a441c69cbb18b298fe))

## [0.1.9](https://github.com/matt-riley/laps/compare/v0.1.8...v0.1.9) (2026-12-27)


### Features

* price repeated tool results by model and recorded input rates ([13e1a57](https://github.com/matt-riley/laps/commit/13e1a57999a575abbd18319170966996e23ae586))

## [0.1.8](https://github.com/matt-riley/laps/compare/v0.1.7...v0.1.8) (2026-12-26)


### Features

* make recommendations actionable and rank them by recent evidence ([#10](https://github.com/matt-riley/laps/issues/10)) ([5372de2](https://github.com/matt-riley/laps/commit/5372de2ff2d600c501c16489238153ec1911c5e9))

## [0.1.7](https://github.com/matt-riley/laps/compare/v0.1.6...v0.1.7) (2026-12-26)


### Features

* estimate time, tokens and cost of repeated tool results ([7e8b55a](https://github.com/matt-riley/laps/commit/7e8b55a2b6164d30414f0662ed56f67296c44f67))

## [0.1.6](https://github.com/matt-riley/laps/compare/v0.1.5...v0.1.6) (2026-12-26)


### Features

* recommend changes from recurring tool patterns across agent histories ([fae0166](https://github.com/matt-riley/laps/commit/fae016695b13cbd1e25e22340bd7a183413d896e))

## [0.1.5](https://github.com/matt-riley/laps/compare/v0.1.4...v0.1.5) (2026-12-26)


### Features

* profile GitHub Copilot CLI sessions and interleaved subagents ([4970e5b](https://github.com/matt-riley/laps/commit/4970e5b0d0874baec80289f7d7fdfa4028d4367c))

## [0.1.4](https://github.com/matt-riley/laps/compare/v0.1.3...v0.1.4) (2026-12-26)


### Features

* profile OpenCode sessions from local SQLite databases ([2f4521f](https://github.com/matt-riley/laps/commit/2f4521f0f620236a47a19b116d82783c9b8e3d34))

## [0.1.3](https://github.com/matt-riley/laps/compare/v0.1.2...v0.1.3) (2026-12-26)


### Features

* profile Antigravity desktop and CLI sessions ([85b2397](https://github.com/matt-riley/laps/commit/85b2397551e989c9f48560390fbac1345574dfb5))

## [0.1.2](https://github.com/matt-riley/laps/compare/v0.1.1...v0.1.2) (2026-12-26)


### Features

* profile Claude Code sessions and track consecutive Bash errors ([cc671e2](https://github.com/matt-riley/laps/commit/cc671e263b325ed9402ba2c688477b65100f8202))

## [0.1.1](https://github.com/matt-riley/laps/compare/v0.1.0...v0.1.1) (2026-12-26)


### Features

* profile Codex sessions and flag unchanged shell reruns ([ea0f080](https://github.com/matt-riley/laps/commit/ea0f08058f38426d9f89cdef55f96bb0a5feba75))

## 0.1.0 (2026-12-26)


### Features

* profile Pi sessions and replay read-only thresholds ([f1bc6eb](https://github.com/matt-riley/laps/commit/f1bc6ebcf4d211047e14c4d67624800a7b629d80))
