# Ayubo QA test plan

Run QA-20261125. Start with ADB package discovery and Maestro hierarchy. Confirm the installed revision, initial session and selectors. Run a no-clear smoke test in JUnit format before independent guest, customer and admin flows. Record assertions, screenshot evidence on non-sensitive screens, filtered app logs when needed, and exit codes. Keep authentication artifacts free of input values. Retry failures at most twice after checking prerequisites.

Guest checks may proceed when the installed app is available. Authenticated checks require verification of dedicated identities and inherited credentials. A non-production backend was confirmed by the requester. Confirm sandbox delivery and payment before any external side effects. Save the case matrix before writes. Existing customers and shared configuration stay outside the mutation scope. For cleanup, remove only the run's records through supported operations.

Verify required fields, accepted and rejected boundaries from the actual validators, cancel behavior, both languages, and data after reopening and process restart. Use the source inventory in TEST_MATRIX.md as the coverage map. Unit and widget coverage does not substitute for device coverage.

## Synthetic fixtures

- Candidate draft product: QA-20261125 Alpine Oat Granola / QA-20261125 Alpen-Hafergranola. SKU QA-20261125-GRAN-500, 500 g, price 8.95. Repeat the SKU for duplicate validation on a second synthetic variant. Use an original synthetic image if executing upload cases.
- Candidate plan: QA-20261125 Orchard Circle / QA-20261125 Obstgartenkreis. Test price 19.95 and independent EN/DE descriptions. Keep unpublished where supported.
- Candidate identity: Lena Weber, qa-20261125-lena@example.invalid. Use for client-side checks. Swap in a provisioned sandbox mailbox for email delivery cases.
- Candidate negative inputs: whitespace-only required values, email without @, verification code 12345, and field-specific boundary values derived from validators. Fixture records created: zero.

