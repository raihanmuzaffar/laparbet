<?php

declare(strict_types=1);

use App\Models\CourierApplication;
use App\Models\CourierProfile;
use App\Models\Order;
use App\Models\Restaurant;
use App\Models\User;
use App\Services\CourierApplicationService;
use Illuminate\Contracts\Console\Kernel;
use Illuminate\Contracts\Http\Kernel as HttpKernel;
use Illuminate\Http\Request;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Str;

$basePath = dirname(__DIR__, 2);
chdir($basePath);
require $basePath.'/vendor/autoload.php';
$app = require $basePath.'/bootstrap/app.php';

$mode = $argv[1] ?? 'run';

if ($mode !== 'run') {
    $app->make(Kernel::class)->bootstrap();
    fwrite(STDOUT, "READY\n");
    fflush(STDOUT);
    if (fgets(STDIN) !== "GO\n") {
        exit(3);
    }

    try {
        $service = app(CourierApplicationService::class);
        if ($mode === 'assignment') {
            $kernel = app(HttpKernel::class);
            $request = Request::create(
                '/api/v1/admin/orders/'.(int) $argv[2].'/assign-courier',
                'POST',
                [],
                [],
                [],
                [
                    'HTTP_ACCEPT' => 'application/json',
                    'CONTENT_TYPE' => 'application/json',
                    'HTTP_AUTHORIZATION' => 'Bearer '.$argv[3],
                ],
                json_encode(['courier_id' => (int) $argv[4]], JSON_THROW_ON_ERROR),
            );
            $response = $kernel->handle($request);
            echo json_encode(['result' => $response->getStatusCode()], JSON_THROW_ON_ERROR), "\n";
            $kernel->terminate($request, $response);
        } elseif ($mode === 'create') {
            $result = $service->create(
                Restaurant::findOrFail((int) $argv[2]),
                User::findOrFail((int) $argv[3]),
                [
                    'candidate_name' => 'Concurrent Candidate',
                    'phone' => (string) $argv[4],
                    'email' => 'concurrent-'.$argv[5].'@example.test',
                    'address' => 'Concurrency test address',
                    'vehicle_type' => 'motorcycle',
                ],
            );
            echo json_encode(['result' => 'created', 'application_id' => $result[0]->id], JSON_THROW_ON_ERROR), "\n";
        } elseif ($mode === 'claim') {
            [$user] = $service->claim(CourierApplication::findOrFail((int) $argv[2]), [
                'token' => (string) $argv[3],
                'phone' => (string) $argv[4],
                'candidate_name' => 'Claimed Candidate',
                'email' => 'claimed-'.$argv[2].'-'.$argv[5].'@example.test',
                'password' => 'A-secure-password-123',
            ]);
            echo json_encode(['result' => 'claimed', 'user_id' => $user->id], JSON_THROW_ON_ERROR), "\n";
        } elseif ($mode === 'activate') {
            $service->activateWithToken(
                CourierApplication::findOrFail((int) $argv[2]),
                null,
                (string) $argv[3],
                'A-secure-password-123',
            );
            echo json_encode(['result' => 'activated'], JSON_THROW_ON_ERROR), "\n";
        } elseif ($mode === 'approve' || $mode === 'reject') {
            $admin = User::findOrFail((int) $argv[3]);
            $application = CourierApplication::findOrFail((int) $argv[2]);
            if ($mode === 'approve') {
                $service->approve($application, $admin);
            } else {
                $service->reject($application, $admin, 'Concurrent rejection test');
            }
            echo json_encode(['result' => $mode], JSON_THROW_ON_ERROR), "\n";
        } else {
            throw new RuntimeException('Unknown worker mode.');
        }
    } catch (Throwable $exception) {
        $status = method_exists($exception, 'getStatusCode') ? $exception->getStatusCode() : 500;
        echo json_encode(['result' => 'error', 'status' => $status, 'message' => $exception->getMessage()], JSON_THROW_ON_ERROR), "\n";
    }
    exit(0);
}

$app->make(Kernel::class)->bootstrap();
if (DB::connection()->getDriverName() !== 'pgsql' || DB::connection()->getDatabaseName() !== 'laparbet_courier_test') {
    fwrite(STDERR, "Refusing to run outside isolated PostgreSQL database laparbet_courier_test.\n");
    exit(2);
}

function workerPair(string $script, callable $arguments): array
{
    $workers = [];
    foreach ([1, 2] as $workerNumber) {
        $pipes = [];
        $process = proc_open(
            [PHP_BINARY, $script, ...$arguments($workerNumber)],
            [0 => ['pipe', 'r'], 1 => ['pipe', 'w'], 2 => ['pipe', 'w']],
            $pipes,
            dirname($script),
        );
        if (!is_resource($process) || fgets($pipes[1]) !== "READY\n") {
            throw new RuntimeException('Worker failed to reach the start barrier.');
        }
        $workers[] = [$process, $pipes];
    }
    foreach ($workers as [$process, $pipes]) {
        fwrite($pipes[0], "GO\n");
        fclose($pipes[0]);
    }
    $responses = [];
    foreach ($workers as [$process, $pipes]) {
        $line = fgets($pipes[1]);
        $responses[] = $line === false
            ? ['result' => 'worker_failed', 'stderr' => stream_get_contents($pipes[2])]
            : json_decode($line, true, flags: JSON_THROW_ON_ERROR);
        fclose($pipes[1]);
        fclose($pipes[2]);
        proc_close($process);
    }
    return $responses;
}

$seller = User::factory()->create();
$restaurant = Restaurant::factory()->create(['user_id' => $seller->id, 'status' => 'active']);
$phone = '0812'.str_pad((string) random_int(1, 99999999), 8, '0', STR_PAD_LEFT);

$create = workerPair(__FILE__, fn (int $worker): array => ['create', (string) $restaurant->id, (string) $seller->id, $phone, (string) $worker]);
$created = CourierApplication::query()->where('restaurant_id', $restaurant->id)->where('phone', $phone)->get();
if (count(array_filter($create, fn (array $row): bool => $row['result'] === 'created')) !== 1 || $created->count() !== 1) {
    throw new RuntimeException('Create race did not produce exactly one active application: '.json_encode($create));
}

$application = $created->firstOrFail();
$application->update(['expires_at' => now()->addDay()]);
$token = 'unavailable-for-replay';
// The create workers do not expose plaintext tokens. Seed a dedicated claim row for the race.
$claimPhone = '0813'.str_pad((string) random_int(1, 99999999), 8, '0', STR_PAD_LEFT);
$claimToken = 'claim-race-token-'.bin2hex(random_bytes(8));
$claimApplication = CourierApplication::create([
    'restaurant_id' => $restaurant->id,
    'candidate_name' => 'Claim Candidate',
    'phone' => $claimPhone,
    'address' => 'Concurrency test address',
    'vehicle_type' => 'motorcycle',
    'status' => 'pending',
    'invitation_token_hash' => hash('sha256', $claimToken),
    'expires_at' => now()->addDay(),
]);
$claim = workerPair(__FILE__, fn (int $worker): array => ['claim', (string) $claimApplication->id, $claimToken, $claimPhone, (string) $worker]);
if (count(array_filter($claim, fn (array $row): bool => $row['result'] === 'claimed')) !== 1 || $claimApplication->fresh()->claimed_at === null) {
    throw new RuntimeException('Claim race did not produce exactly one successful claim: '.json_encode($claim));
}

$admin = User::factory()->create();
$decisionApplication = CourierApplication::create([
    'restaurant_id' => $restaurant->id,
    'applicant_user_id' => $claimApplication->applicant_user_id,
    'candidate_name' => 'Decision Candidate',
    'phone' => '0814'.str_pad((string) random_int(1, 99999999), 8, '0', STR_PAD_LEFT),
    'address' => 'Concurrency test address',
    'vehicle_type' => 'motorcycle',
    'status' => 'pending',
    'candidate_confirmed_at' => now(),
]);
$decision = workerPair(__FILE__, fn (int $worker): array => [$worker === 1 ? 'approve' : 'reject', (string) $decisionApplication->id, (string) $admin->id]);
$finalStatus = $decisionApplication->fresh()->status;
if (!in_array($finalStatus, ['approved', 'rejected'], true) || count(array_filter($decision, fn (array $row): bool => in_array($row['result'], ['approve', 'reject'], true))) !== 1) {
    throw new RuntimeException('Approve/reject race produced an inconsistent result: '.json_encode($decision));
}

$activationUser = User::query()->create([
    'name' => 'Activation Candidate',
    'email' => 'activation-race-'.bin2hex(random_bytes(6)).'@example.test',
    'phone' => '0816'.str_pad((string) random_int(1, 99999999), 8, '0', STR_PAD_LEFT),
    'password' => Str::random(96),
]);
$activationToken = 'activation-race-'.bin2hex(random_bytes(12));
$activationApplication = CourierApplication::create([
    'restaurant_id' => $restaurant->id,
    'applicant_user_id' => $activationUser->id,
    'candidate_name' => $activationUser->name,
    'phone' => $activationUser->phone,
    'email' => $activationUser->email,
    'address' => 'Concurrency test address',
    'vehicle_type' => 'motorcycle',
    'status' => 'approved',
    'candidate_confirmed_at' => now(),
    'approved_at' => now(),
    'activation_token_hash' => hash('sha256', $activationToken),
    'activation_expires_at' => now()->addDay(),
]);
$activation = workerPair(__FILE__, fn (): array => ['activate', (string) $activationApplication->id, $activationToken]);
$activationResults = array_column($activation, 'result');
if (count(array_filter($activationResults, fn (string $result): bool => $result === 'activated')) !== 1
    || count(array_filter($activationResults, fn (string $result): bool => $result === 'error')) !== 1
    || $activationApplication->fresh()->activated_at === null
    || $activationApplication->fresh()->activation_token_hash !== null
    || ! $activationUser->fresh()->hasRole('courier')) {
    throw new RuntimeException('Activation race did not produce exactly one success: '.json_encode($activation));
}

$assignmentAdmin = User::factory()->admin()->create();
$assignmentSeller = User::factory()->restaurant()->create();
$assignmentRestaurant = Restaurant::factory()->create(['user_id' => $assignmentSeller->id, 'status' => 'active']);
$assignmentCourier = User::factory()->courier()->create();
CourierProfile::create([
    'user_id' => $assignmentCourier->id,
    'vehicle_type' => 'motorcycle',
    'availability_status' => 'available',
    'is_verified' => true,
    'verified_at' => now(),
]);
CourierApplication::create([
    'restaurant_id' => $assignmentRestaurant->id,
    'applicant_user_id' => $assignmentCourier->id,
    'candidate_name' => $assignmentCourier->name,
    'phone' => '0815'.str_pad((string) random_int(1, 99999999), 8, '0', STR_PAD_LEFT),
    'address' => 'Concurrency test address',
    'vehicle_type' => 'motorcycle',
    'status' => 'approved',
    'candidate_confirmed_at' => now(),
    'approved_at' => now(),
]);
$assignmentOrder = Order::create([
    'order_number' => 'CONC-'.Str::ulid(),
    'user_id' => User::factory()->create()->id,
    'restaurant_id' => $assignmentRestaurant->id,
    'status' => 'ready_for_pickup',
    'delivery_method' => 'platform_courier',
]);
$assignmentToken = $assignmentAdmin->createToken('courier-concurrency-test')->plainTextToken;
$assignment = workerPair(__FILE__, fn (int $worker): array => ['assignment', (string) $assignmentOrder->id, $assignmentToken, (string) $assignmentCourier->id]);
if (count(array_filter($assignment, fn (array $row): bool => $row['result'] === 201)) !== 1 || count(array_filter($assignment, fn (array $row): bool => $row['result'] === 409)) !== 1) {
    throw new RuntimeException('Assignment race did not produce one success and one conflict: '.json_encode($assignment));
}

echo json_encode([
    'database' => DB::connection()->getDatabaseName(),
    'create_race' => $create,
    'claim_race' => $claim,
    'approve_reject_race' => $decision,
    'final_decision_status' => $finalStatus,
    'activation_race' => $activation,
    'assignment_race' => $assignment,
    'independent_connections' => true,
], JSON_PRETTY_PRINT | JSON_THROW_ON_ERROR), "\n";
