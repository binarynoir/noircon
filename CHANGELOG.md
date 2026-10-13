# Changelog

All notable changes to this project will be documented in this file.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.1.0/),
and this project adheres to [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

## [Unreleased]

- none

## [1.1.0] - 2026-10-13

### Fixed

- HTTP/S checks failed for any site that redirects, because the status of the first response was used
- Certificate checks always waited for the full timeout
- An `EXPIRY_DAYS` value without a unit, such as `30`, was read as seconds; it is now read as days
- Domain expiry dates in `DD-Mon-YYYY` form could not be read on macOS
- `PORT` was added after the path of an HTTP URL instead of after the host
- Host names that start with `-` could be read as options by `ping` and `nc`
- Status command output was never logged
- The example alert scripts read a `TITLE` setting that NoirCon never sends, so alerts had no subject, and messages with quotes produced invalid JSON
- Running with Bash 3.2, the macOS default, now prints a clear error instead of failing partway through
- `-v, --verbose` was rejected unless `-L, --log-level` was also given
- `--clean` deleted the default cache directory instead of the one set in the configuration file
- `--restart` did nothing when the service was stopped
- Stopping the service could take up to a full check interval; it now stops immediately
- Settings carried over from one connection to the next, so a connection without its own setting used the previous connection's value
- Pushover notifications were built with `eval`, so text in a notification could run as shell code; desktop notifications on macOS and Windows broke on quotes
- The Windows desktop notification opened a dialog that paused checks until it was closed; it is now a notification balloon
- Invalid intervals and timeouts are rejected with a clear error instead of being misread
- `--init` built the configuration file by pasting values into JSON, so a quote in a value made the file invalid
- The Brewfile used commands Homebrew does not support; it now lists the development dependencies

### Changed

- Notification titles start with `SYSTEM_NAME`
- `--list-connections` shows when each connection was last checked, and lists connections that have not been checked yet
- `--history` includes a count of unknown results
- `--status` exits with status 3 when the service is not running, so scripts can check it
- Configuration settings are no longer exported as environment variables to the commands NoirCon runs; commands still receive the settings as their argument
- Unknown keys in the configuration file are ignored with a warning
- The Dockerfile builds from the local checkout, runs as an unprivileged user, and runs NoirCon in the foreground so `docker logs` and `docker stop` work
- The systemd and launchd examples in the README run NoirCon in the foreground; with `--start` the service manager restarted it in a loop

### Security

- Removed `test/noircon_mine.json`, which held Pushover keys, from the repository and ignored personal configuration files
- The configuration file, log file and cache directory are created readable only by you
- Pushover keys no longer appear in the process list or in debug logs
- The cache directory is refused if it belongs to another user, is a system directory, or is your home directory or one above it
- A stale PID file can no longer make `--stop` signal an unrelated process

### Added

- An offline test suite, `test/test.sh`
- A GitHub Actions workflow that runs ShellCheck and the tests on Linux and macOS
- The release workflow runs the tests first and checks that the tag matches `VERSION`; the release script checks for a clean `main` branch and a changelog entry

## [1.0.5] - 2026-10-13

### Fixed

- `--help`, README and man page: `-d, --desktop` no longer says notifications use AppleScript; they work on macOS, Linux and Windows
- README: remove a stray sentence from the Docker instructions

## [1.0.4] - 2025-01-01

### Fixed

- Issue where script would not run

## [1.0.3] - 2024-12-30

### Fixed

- Minor variable protections

## [1.0.2] - 2024-12-17

### Fixed

- Failure to run when there is no configuration file
- Repeat N times fails to run properly in some instances

## [1.0.1] - 2024-12-17

### Changed

- Reorder of some configuration functions

## [1.0.0] - 2024-12-17

### Added

- Initial release
