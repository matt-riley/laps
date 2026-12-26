# laps

Use the project pin with `mise exec -- blood`. Run `blood guide` and
`blood guide std` for Blood syntax and APIs. Check changes with `blood test`,
`blood check`, `blood lint` and `blood build --release -o laps`.
The property test uses the VM. Use `blood test --release --skip-tag vm` for
the native release suite.

Keep the scanner read-only. Use synthetic events in tests. Keep private
session data, arguments, tool output and generated reports out of the repo.
