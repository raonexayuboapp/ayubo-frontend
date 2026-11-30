# QA progress

- 2026-11-25. Read the QA instructions, checked Git state and inventoried 45 screen files, role gates, service entry points and localization catalogs.
- 2026-11-25. Ran static analysis and the existing 24-test suite successfully.
- 2026-11-25. Reproduced the Pixel 7 startup failure and isolated insufficient disk space on C:.
- 2026-11-25. Recorded the non-production backend confirmation. Dedicated test account and credential availability pending.
- Resume with ADB connection and package verification, safe Maestro hierarchy and smoke, then guest checks. Continue with customer/admin scenarios once prerequisites hold.


- 2026-11-25. Resumed on online emulator-5554 and verified Ayubo 1.0.0+1. Two JUnit smoke attempts aborted on the Maestro transport.
- 2026-11-25. Ran ADB input with Maestro hierarchy assertions. Passed ten guest checks spanning startup, navigation, cart, login validation, recovery validation, registration entry, locale switching, and search. Captured three guest screenshots and one filtered app ANR event. Cart ANR did not recur on retry.
- Remaining work includes broader guest feature and boundary coverage, authenticated customer and admin checks, session and data persistence, and fixing the Maestro runner. Dedicated QA credentials remained unavailable.


- 2026-11-25. Manually swiped Products, product detail, registration, and Family. Tested guest cart, voucher, and favourites gates, changed the catalog sort, and verified rejection of synthetic registration data. Seven checks passed. One interrupted Favourites attempt was recorded separately from its passing retry.

- 2026-11-25. Signed in to the confirmed customer QA account and passed 13 checks. Verified cart cleanup and authenticated state after restart. Order and payment completion remain pending sandbox verification.

- 2026-11-25. Passed physical checkout and simulated payment, receipt opening, digital membership purchase and activation, and digital gift voucher purchase and wallet verification. Created two synthetic addresses and tested voucher quantity boundaries and an empty claim.
