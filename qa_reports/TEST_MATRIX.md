# Ayubo QA matrix

UI rows are scenario groups. Six groups have partial coverage, with device results listed below. Admin/customer rows additionally require dedicated identities. Product archive is visible in source. No hard-delete screen action was verified for product or plan records. The Android launcher manifest has no app-link intent filter.

| ID | Priority | Role | Screens or surface | Steps and expected coverage | Actual / status | Evidence |
| --- | --- | --- | --- | --- | --- | --- |
| UI-01 | P0 | Guest | AuthGate, Home | Launch without clearing state. Assert Home navigation, guest prompts, sections and retry. | Partial, see device checks | EXECUTION_LOG.md |
| UI-02 | P1 | Guest | Products, ProductDetail | Browse, search, sort, filter, paginate, open variants/images, check quantity and availability, return. | Partial, see device checks | EXECUTION_LOG.md |
| UI-03 | P1 | Guest | Family, MembershipPlan | Open plans and pricing, details and sign-in gates. Check voucher and loyalty entry points. | Partial, see device checks | EXECUTION_LOG.md |
| UI-04 | P1 | Guest | Cart | Verify empty or sign-in state, Back, and navigation destinations. | Partial, see device checks | EXECUTION_LOG.md |
| UI-05 | P1 | Guest | Login, Register, ForgotPassword | Check empty and malformed forms, visibility toggles, Back and validation. Use allowlisted synthetic identities for submissions only. | Partial, see device checks | EXECUTION_LOG.md |
| UI-06 | P0 | Test identity | Verify, ResetPassword, Login | Exercise verification, resend, invalid and valid login, session restoration and logout using sandbox email. | Remaining scope unexecuted / Blocked | EXECUTION_LOG.md |
| UI-07 | P1 | Customer | Profile, ChangePassword, Addresses, AddressForm, Favourites | Check view/edit and validation, cancel, persistence/default address, favourite toggles and cleanup on dedicated fixtures. | Remaining scope unexecuted / Blocked | EXECUTION_LOG.md |
| UI-08 | P0 | Customer | Cart, Checkout, OrderPlaced, Payment, Orders, OrderDetail | Check add/remove/undo, quantity limits, address/tax/shipping, vouchers, totals, place/cancel, receipt and simulated payment outcomes. | Remaining scope unexecuted / Blocked | EXECUTION_LOG.md |
| UI-09 | P1 | Customer | Family, MembershipPlan, Loyalty, Vouchers, VoucherDetail | Check joining, benefits and status, loyalty history, voucher purchase/claim/details, pagination and reopen. | Remaining scope unexecuted / Blocked | EXECUTION_LOG.md |
| UI-10 | P1 | Admin | AdminMenu, AdminUsers, AdminUserDetails | Check admin gate, search and pagination, synthetic account role/status and membership lifecycle controls. | Remaining scope unexecuted / Blocked | EXECUTION_LOG.md |
| UI-11 | P0 | Admin | AdminProducts, AdminProductForm | Check list filters, draft/create/edit/archive, EN/DE fields, image add/reorder/remove, variants, duplicate SKU, invalid EAN and price boundaries, reopen/restart. | Remaining scope unexecuted / Blocked | EXECUTION_LOG.md |
| UI-12 | P0 | Admin | AdminMembershipPlans, AdminMembershipPlanForm | Check create/edit/activation, EN/DE names/descriptions/benefits, validation, decimal boundaries, cancel and reopen/restart. | Remaining scope unexecuted / Blocked | EXECUTION_LOG.md |
| UI-13 | P1 | Admin | AdminCategories, AdminCategoryForm | Check hierarchy, selection, required fields, create/edit and persistence using synthetic categories. | Remaining scope unexecuted / Blocked | EXECUTION_LOG.md |
| UI-14 | P1 | Admin | AdminStock, AdminStockHistory | Check stock adjustments, validation and history for a synthetic variant. | Remaining scope unexecuted / Blocked | EXECUTION_LOG.md |
| UI-15 | P1 | Admin | AdminShipping, AdminTaxRates | Check dialogs, validation, effective dates and persistence in an isolated tenant. | Remaining scope unexecuted / Blocked | EXECUTION_LOG.md |
| UI-16 | P1 | Admin | AdminVouchers, AdminVoucherIssue, AdminVoucherDetail, AdminVoucherAmounts | Check filters, synthetic issue/assignment/expiry/cancel, preset amount rules and persistence. | Remaining scope unexecuted / Blocked | EXECUTION_LOG.md |
| UI-17 | P1 | Admin | AdminOrders, AdminOrderDetail, AdminRefundDialog | Check list, detail, transitions and sandbox refund using test orders. | Remaining scope unexecuted / Blocked | EXECUTION_LOG.md |
| UI-18 | P1 | Guest/customer/admin | Settings and all discoverable routes | Check EN/DE switching, truncation, Unicode, fallback, theme and restart. Verify whether installed guest settings are reachable. | Partial, see device checks | EXECUTION_LOG.md |
| UI-19 | P1 | Guest/customer/admin | Network and navigation states | Check loading, empty, errors and retry across independent screens. Interrupt only after safe setup. | Remaining scope unexecuted / Blocked | EXECUTION_LOG.md |
| WB-01 | P0 | Local | Analyzer | Run Flutter analysis with existing dependencies | Exit 0, no issues / Passed | EXECUTION_LOG.md |
| WB-02 | P0 | Local | Existing tests | Run all existing money, voucher, home logic and home widget tests | Exit 0, 24 assertions reported as passing tests / Passed | EXECUTION_LOG.md |
| WB-03 | P1 | Local | EN/DE catalogs | Compare non-metadata message key sets | 454 keys each, no difference / Passed | EXECUTION_LOG.md |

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

