# Ayubo Flutter QA summary

On emulator-5554 (Pixel 7), 10 narrowly scoped guest checks passed, one initial Cart attempt failed with an Android ANR, and the Maestro smoke case was blocked by the Maestro device server. The Cart retry passed. Device checks used ADB input with selectors located through Maestro hierarchy. Both Maestro JUnit attempts aborted before app steps. Flutter analysis and all 24 existing tests passed in the initial phase. EN and DE catalogs had 454 matching keys.

| Counting unit | Planned | Passed | Failed | Blocked | Skipped | Not run |
| --- | ---: | ---: | ---: | ---: | ---: | ---: |
| Individually tracked device checks | 12 | 10 | 1 | 1 | 0 | 0 |
| Initial static checks | 3 | 3 | 0 | 0 | 0 | 0 |
| Tests within the existing Flutter suite | 24 | 24 | 0 | 0 | 0 | 0 |

These counts apply to the checks listed above. The full-coverage matrix still has 19 UI scenario groups, of which six have partial coverage and 13 remain blocked or unexecuted. In particular, admin product and membership CRUD, authenticated customer flows, locale persistence after restart, product and plan persistence, and external integrations remain unverified. Dedicated QA account confirmation remains pending, and both MAESTRO_ADMIN variables were absent when checked. The requester confirmed the backend is non-production.

The installed package com.example.ayubo_customer_app was Android version 1.0.0+1. Its exact source revision is unverified. Repository baseline c3c5f7c had pre-existing checkout and API-service edits. No fixture records were created, no application logic was edited, and no app data was cleared.

Three guest screenshots are available locally under %TEMP%/ayubo-qa-20261125/evidence. The filtered Android event and JUnit paths are recorded in EXECUTION_LOG.md.


## Manual interaction follow-up

Eight additional checks were executed. Seven passed, and one initial Favourites attempt was blocked by lost window focus. Its retry passed. Cumulative device totals are 20 checks, 17 passed, one failed, two blocked, zero skipped, and zero not run within these tracked checks. Broader matrix coverage remains partial. The catalog sort selection changed successfully. Relative ordering remains unverified because only one product was observed. Valid persisted submissions and admin changes require the dedicated test account and credentials, which remain unavailable.

## Signed-in customer follow-up

Thirteen customer checks passed. The dedicated customer account signed in successfully. Tested authenticated favourites, cart and checkout entry, Profile subpages, empty address validation, membership details and session recovery. Cumulative device totals are 33 tracked checks, 30 passed, one failed and two blocked. Full coverage remains incomplete. Order placement, payment, receipt download, membership enrollment, voucher redemption, saved address CRUD, profile edits, password changes and logout were not executed. Payment and notification isolation were unverified. The newly added cart item and favourite were removed. No order or address was created.

## Expanded customer run checkpoint

Twelve additional customer checks passed, including three simulated paid orders, receipt opening, active membership verification, synthetic shipping and billing addresses, voucher quantity limits, and voucher wallet verification. The newer payment and wallet evidence supersedes earlier pending entries for these paths. Historic counts in earlier sections are retained.
