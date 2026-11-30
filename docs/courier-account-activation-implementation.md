# Courier Account Activation Implementation

Status: **NOT READY**

## Implemented in this continuation

- Added activation token fields through `2026_12_02_100000_add_courier_activation_tokens.php`: token hash, expiry, and activation timestamp. The model hides the activation hash.
- Admin approval generates a random 64 character activation token for an unactivated application, stores only SHA-256, and returns the plaintext once in the approval response. Approval remains locked/transactional.
- Added public, rate limited `POST /api/v1/courier/applications/{application}/activate`; it validates approved state, expiry, one-time hash, application identity, and sets a Laravel hashed password transactionally.
- Rejection clears activation token material. Existing authenticated `claim-existing` continues to associate an account without changing its identity fields; approval adds courier role with `syncWithoutDetaching`.
- The Flutter invitation claim screen remains password-free from the previous change.

## Incomplete requirements / blockers

- The current new-applicant claim still creates a user before approval with an unpredictable password. The requested account creation only during activation is not fully achieved.
- Existing-account activation route and screen are incomplete. Admin approval's one-time activation token distribution is not yet integrated into a safe candidate delivery process; no SMS/WhatsApp provider exists.
- Flutter now has an invitation explanation screen, an invitation claim form without password, application status cards with refresh, rejection reason display, and password activation form for approved applications. Activation calls the authenticated API and then reloads backend status.
- AuthGate now lets users whose backend roles include both customer and courier switch dashboard mode without logout. Courier dashboard offers the reverse switch. Seller/admin/customer routing remains based on backend roles.
- Flutter still does not provide a complete existing-account login return path from invitation claim, and the claim API response/session contract needs alignment with staged account activation. The new activation UI follows the current authenticated activation endpoint.
- Dedicated widget tests for the new courier flows have not been added. Backend PostgreSQL verification and migration for activation token fields have not been run. Therefore token issuance flow remains unverified and is not claimed complete.
- Two-connection activation race coverage and the complete required backend tests have not been run.
- `flutter analyze`: passed, no issues.
- `flutter test`: passed, 44 tests.
- The prior PostgreSQL claim suite's HTTP 429 test isolation issue remains unresolved. Production throttling was not weakened.
- New migration has not been run. No database was migrated in this continuation.

## Verification

- PHP syntax checks passed for `CourierApplicationService.php` and `CourierApplicationController.php` inside the app container.
- The Flutter full test suite was run and passed. No PostgreSQL backend suite was run against the latest backend contract in this continuation.
- No migration, deployment, commit, or push was performed.

## Files changed

- `backend/app/Services/CourierApplicationService.php`
- `backend/app/Http/Controllers/Api/V1/CourierApplicationController.php`
- `backend/app/Models/CourierApplication.php`
- `backend/routes/api.php`
- `backend/database/migrations/2026_12_02_100000_add_courier_activation_tokens.php`
- `backend/tests/Feature/Api/V1/CourierApplicationTest.php` (test changes from previous continuation; not yet verified)
- `mobile/lib/services/api_client.dart`
- `mobile/lib/features/courier/screens/courier_onboarding_screen.dart`
- `mobile/lib/features/courier/screens/courier_applications_screen.dart`
- `mobile/lib/features/courier/screens/courier_dashboard_screen.dart`
- `mobile/lib/features/auth/auth_gate.dart`
- `docs/courier-account-activation-implementation.md`

Further implementation and PostgreSQL/Flutter verification are required before this can be marked READY FOR END-TO-END TESTING.
