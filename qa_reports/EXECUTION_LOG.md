# Execution log

Run date 2026-11-25 (Asia/Colombo). Earlier commands did not capture individual wall-clock timestamps.

| Command or check | Outcome |
| --- | --- |
| flutter --version | Flutter 3.47.9, Dart 3.13.7 |
| flutter devices | Exit 0, Windows and browsers only |
| Android SDK platform-tools adb.exe devices -l | Exit 0, empty Android device list, including after retry |
| flutter emulators | Exit 0, one configured AVD named Pixel_7 |
| maestro --help, maestro test --help, maestro hierarchy --help | CLI help inspected for explicit device targeting and artifacts |
| maestro --version, maestro list-devices | 2.12.1, no Android target |
| flutter emulators --launch Pixel_7 | Exit 1, startup failed |
| SDK emulator.exe -avd Pixel_7 -no-snapshot-save -verbose | Exit 1, fatal insufficient disk space |
| System.IO.DriveInfo | C: 576618496 available bytes, D: 64028004352 available bytes |
| flutter analyze --no-pub | Exit 0, no issues found |
| flutter test --no-pub --reporter expanded | Exit 0, 24 tests passed |
| Parse app_en.arb and app_de.arb and compare message key sets | 454 per locale, identical sets |
| Admin environment presence check | Both required variables absent at time of check. Values never read into output. |

Maestro hierarchy and JUnit smoke require a connected device. No UI action, screenshot or app log was collected. No raw diagnostic output was persisted. No emulator data was wiped and no app was reinstalled.


## Emulator resumed on 2026-11-25

- SDK ADB found one online device, emulator-5554. Package version 1.0.0+1 and foreground MainActivity confirmed. Installed revision unverified. Both required environment variables absent.
- Initial Maestro hierarchy exited 0 and revealed Home, Products, Family, Cart and App Settings. Maestro test with JUnit exited 1 at 11:57:28 on deviceInfo. Retry with --no-reinstall-driver exited 1 at 11:59:29 at the same method. JUnit paths are smoke.xml and smoke-retry.xml. Times are those reported by the host command output.
- ADB uiautomator dump produced no XML and exited 137 on the explicit retry. Maestro hierarchy remained usable. ADB taps targeted the center of matched clickable accessibility bounds. Language dropdown used a right-side tap within the merged row since no separate dropdown node was exposed.
- First ADB Cart tap did not expose the guest prompt. Android window focus showed Application Not Responding. Filtered Android event: 11-25 12:03:44.790 am_anr, pid 3084, com.example.ayubo_customer_app, input dispatching timed out. No matching second ANR was observed through the immediate retry. No log buffer was cleared.
- ADB am force-stop and am start -W relaunched only Ayubo. The initial wait reported timeout at 23.196 seconds. The next check observed MainActivity in focus under pid 5441. The Cart retry and guest navigation then succeeded.
- Assertion selectors were corrected after inspecting Flutter semantics. The visible Email Address is exposed through a hint, and Language and English share a row. These selector mismatches were not counted as product failures. Grouped Back actions did not consistently reach the expected route. Independent cases resumed after checking the current hierarchy.
- Screenshot files under %TEMP%/ayubo-qa-20261125/evidence are guest-cart-en.png (165221 bytes), guest-settings-de.png (413440 bytes), and guest-cart-de.png (169623 bytes). No screenshots were taken in authentication forms. Raw Maestro tool artifacts remain in the local temp folder outside Git.

## Resumed device checks

| ID | Status | Actual result | Evidence |
| --- | --- | --- | --- |
| DEV-01 | passed | ADB relaunch eventually reached foreground Home, with the first tab visible. | EXECUTION_LOG.md |
| DEV-02 | blocked | Maestro JUnit smoke aborted before application steps on both attempts. Device server died at deviceInfo. | smoke.xml and smoke-retry.xml |
| DEV-03 | failed | First Cart attempt did not display the guest prompt. Android showed ANR and logged input dispatch timeout. | BUG_REPORT.md and EXECUTION_LOG.md |
| DEV-04 | passed | Cart retry after process restart showed Log In to View Cart, and Back from Login returned to Cart. | Guest Cart screenshot and EXECUTION_LOG.md |
| DEV-05 | passed | Products tab opened Ceylon Organic Collection. | EXECUTION_LOG.md |
| DEV-06 | passed | Family tab opened Privileges & Gifting. Android Back returned to Home. | EXECUTION_LOG.md |
| DEV-07 | passed | Login displayed both required-field messages on empty submit. | EXECUTION_LOG.md |
| DEV-08 | passed | Login rejected malformed synthetic email qa-20261125-lena. | EXECUTION_LOG.md |
| DEV-09 | passed | Forgot Password opened and Send Reset Code showed a validation error for invalid input. | EXECUTION_LOG.md |
| DEV-10 | passed | English to German switched Settings, Home tab and guest Cart. Switched back to English and confirmed Home. | German Settings and Cart screenshots and EXECUTION_LOG.md |
| DEV-11 | passed | Registration opened from Login and exposed First name. Back returned to Login. Registration submission was outside this check. | EXECUTION_LOG.md |
| DEV-12 | passed | Synthetic query qa20261125noayahit displayed No products found. Clear search restored the empty field. | EXECUTION_LOG.md |


Manual device input used ADB shell input swipe, tap, text, and Back on emulator-5554. Assertions used Maestro hierarchy. Scroll gestures used screen coordinates on the 1080 × 2400 emulator, and taps used observed accessibility bounds. No test records were created. The catalog sort screenshot is %TEMP%/ayubo-qa-20261125/evidence/manual-product-sort.png (405449 bytes). The Favourites interruption was followed by a successful retry.

## Manual swipes, form entry and button checks

| ID | Status | Actual result |
| --- | --- | --- |
| MAN-01 | passed | Swiped up and down in Products, opened Organic Ceylon Cinnamon Powder, verified the detail route and swiped its content. |
| MAN-02 | passed | Pressed product Add to Cart. The guest sign-in prompt appeared. Cancel returned to product detail. |
| MAN-03 | passed | Entered Lena2, Weber and 12345678. Swiped to Register Account and tapped it. Form rejected digits in the name, the eight-digit phone number and the missing email. |
| MAN-04 | passed | Opened the catalog sort menu, selected Price: Low to High and confirmed the displayed choice. Only one product was observed, so relative ordering was unverified. |
| MAN-05 | passed | Opened Family and swiped twice to expose Membership Plans, plan cards and Gift Vouchers. |
| MAN-06 | passed | Pressed Buy Voucher, verified the quantity sheet and €200.00 total, pressed Add to Cart, verified the guest sign-in gate and canceled back to Family. |
| MAN-07 | blocked | Initial Favourites tap lost app window focus before the prompt could be verified. No new matching Android ANR or crash event was present. |
| MAN-08 | passed | Retried Add to favourites. Save to Favourites appeared. Cancel returned to the unchanged Add to favourites control. |


Signed-in customer testing used ADB to tap, swipe and enter input and Maestro hierarchy for assertions. The initial Cart selector changed when the badge appeared. Its stable Tab 4 label succeeded. The first restart inspection ran before Home was visible. The next check verified the restored customer session. Address error copy was confirmed against the source after an initial selector mismatch. The Android Back destination after the address form was not verified, so Family was tested independently. Credentials and customer details are omitted. The cart screenshot is %TEMP%/ayubo-qa-20261125/evidence/qa-customer-cart.png (211392 bytes).

## Signed-in customer checks

| ID | Status | Actual result |
| --- | --- | --- |
| CUS-01 | passed | Signed in with the provided dedicated customer account. The signed-in empty Cart appeared. |
| CUS-02 | passed | On the cinnamon product, Add to favourites changed to Remove from favourites. Tapping again restored the initial state. |
| CUS-03 | passed | Added the cinnamon product from its detail page. The product appeared in Cart and Proceed to Checkout was available. |
| CUS-04 | passed | Checkout opened and exposed shipping, billing, delivery and Place Order controls. No order was placed. |
| CUS-05 | passed | Removed only the newly added item and verified that Cart returned to empty. |
| CUS-06 | passed | Opened customer Orders from Profile and matched an order screen label. |
| CUS-07 | passed | Opened customer Favourites from Profile and matched a saved-items screen label. |
| CUS-08 | passed | Opened customer Delivery Addresses from Profile and matched an address screen label. |
| CUS-09 | passed | Opened customer Vouchers and Credit from Profile and matched a voucher screen label. |
| CUS-10 | passed | Opened customer Rewards from Profile and matched a loyalty screen label. |
| CUS-11 | passed | After restarting only the app process and allowing it to load, verified the signed-in empty Cart returned without the guest gate. |
| CUS-12 | passed | Tapped Save Address on an incomplete add-address form. Observed client validation matching the street, city or postal-code rule. No address was saved. |
| CUS-13 | passed | Opened Family, swiped to a plan, pressed View Details and matched a plan control or detail label. Did not enroll. |


Expanded run on emulator-5554 used ADB taps, swipes, text input and Maestro hierarchy. Voucher quantity used the centers of the observed unlabeled stepper bounds. Evidence files under %TEMP%/ayubo-qa-20261125/evidence: qa-customer-simulated-paid.png and qa-customer-voucher-paid.png. Receipt verification used Android's foreground PDF viewer activity, and no receipt content was written to the report. Checkout actions were executed with explicitly confirmed simulated payments.

## Expanded customer test run

| ID | Status | Actual result |
| --- | --- | --- |
| FULL-01 | passed | Created the synthetic delivery address QA-Testweg 17, 10115 Berlin in Checkout and saw it listed with Standard shipping. |
| FULL-02 | passed | Physical checkout showed €20.00 shipping and €26.29 total. Place Order remained disabled before terms. After acceptance, order was created. |
| FULL-03 | passed | Physical order Pay Now returned paid status for the €26.29 total. |
| FULL-04 | passed | Receipt (PDF) opened Android's PDF viewer. Order Details showed paid, cinnamon, €26.29 and the synthetic street. |
| FULL-05 | passed | Join Now added a membership plan to Cart. Digital checkout displayed billing controls without a delivery step. |
| FULL-06 | passed | Saved synthetic billing address QA-Rechnungsweg 24, 10115 Berlin. Placed the membership order. |
| FULL-07 | passed | Opened unpaid membership order cancellation dialog, chose Keep Order and confirmed Pay Now remained available. |
| FULL-08 | passed | Paid membership order from Order Details using the configured simulator. Payment screen showed Payment Successful. Family then displayed ACTIVE membership and shopping credit. |
| FULL-09 | passed | Gift voucher quantity increased to 10, ignored an extra increase, returned to 1, and updated the total from €200.00 to €400.00 to €2,000.00 as quantities changed. |
| FULL-10 | passed | Added one €200.00 gift voucher, placed a digital order and verified the simulated Paid result. |
| FULL-11 | passed | Opened wallet and the new €200.00 voucher detail. Verified its €200.00 balance without logging the redeemable code. |
| FULL-12 | passed | Opened the wallet claim form, submitted the empty field and observed required-field validation. |

