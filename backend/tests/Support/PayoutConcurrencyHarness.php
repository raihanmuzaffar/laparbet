<?php

declare(strict_types=1);

use App\Models\Order;
use App\Models\Payment;
use App\Models\Restaurant;
use App\Models\User;
use App\Services\Restaurants\SellerEarningsService;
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

if ($mode === 'request-worker') {
    $restaurantId = (int) ($argv[2] ?? 0);
    $token = (string) ($argv[3] ?? '');
    $amount = (int) ($argv[4] ?? 0);
    $key = (string) ($argv[5] ?? '');
    fwrite(STDOUT, "READY\n");
    fflush(STDOUT);

    if (fgets(STDIN) !== "GO\n") {
        exit(3);
    }

    try {
        fwrite(STDERR, "request-worker-dispatching\n");
        fflush(STDERR);
        $kernel = $app->make(HttpKernel::class);
        $request = Request::create(
            "/api/v1/restaurants/$restaurantId/payouts",
            'POST',
            [],
            [],
            [],
            [
                'HTTP_ACCEPT' => 'application/json',
                'CONTENT_TYPE' => 'application/json',
                'HTTP_AUTHORIZATION' => 'Bearer '.$token,
                'HTTP_IDEMPOTENCY_KEY' => $key,
            ],
            json_encode(['amount' => $amount], JSON_THROW_ON_ERROR),
        );
        $response = $kernel->handle($request);
        $body = $response->getContent();
        $kernel->terminate($request, $response);
        $decoded = json_decode($body, true);

        echo json_encode([
            'http_status' => $response->getStatusCode(),
            'payout_id' => is_array($decoded) ? ($decoded['data']['payout']['id'] ?? null) : null,
            'idempotent_replay' => is_array($decoded) ? ($decoded['data']['idempotent_replay'] ?? null) : null,
            'message' => is_array($decoded) ? ($decoded['message'] ?? null) : $body,
        ], JSON_THROW_ON_ERROR), "\n";
    } catch (Throwable $exception) {
        echo json_encode(['worker_error' => $exception->getMessage()], JSON_THROW_ON_ERROR), "\n";
        exit(4);
    }

    exit(0);
}

$app->make(Kernel::class)->bootstrap();

if ($mode === 'lock-holder') {
    $restaurantId = (int) ($argv[2] ?? 0);
    $connection = DB::connection();
    $connection->beginTransaction();
    $connection->table('restaurants')->where('id', $restaurantId)->lockForUpdate()->first();
    fwrite(STDOUT, "READY\n");
    fflush(STDOUT);

    if (fgets(STDIN) !== "GO\n") {
        $connection->rollBack();
        exit(3);
    }

    $connection->commit();
    fwrite(STDOUT, "RELEASED\n");
    exit(0);
}

if (DB::connection()->getDriverName() !== 'pgsql'
    || DB::connection()->getDatabaseName() !== 'laparbet_phase5b_test') {
    fwrite(STDERR, "Refusing to run: expected isolated PostgreSQL database laparbet_phase5b_test.\n");
    exit(2);
}

$databaseInfo = DB::selectOne('select current_database() as database, inet_server_addr()::text as address, version() as version');
$indexExists = DB::table('pg_indexes')
    ->where('schemaname', 'public')
    ->where('indexname', 'idx_payouts_restaurant_idempotency')
    ->exists();

if (! $indexExists) {
    fwrite(STDERR, "Required payout idempotency index is missing; run only the test database migrations first.\n");
    exit(2);
}

function makeScenario(int $eligibleBalance): array
{
    $owner = User::factory()->restaurant()->create();
    $restaurant = Restaurant::factory()->create([
        'user_id' => $owner->id,
        'status' => 'active',
    ]);
    $customer = User::factory()->create();
    $order = $restaurant->orders()->create([
        'order_number' => 'LB-'.Str::ulid(),
        'user_id' => $customer->id,
        'status' => 'delivered',
        'delivery_method' => 'pickup',
        'subtotal' => $eligibleBalance,
        'delivery_fee' => 0,
        'service_fee' => 0,
        'discount' => 0,
        'total' => $eligibleBalance,
        'completed_at' => now(),
    ]);
    $payment = Payment::create([
        'payment_number' => 'LPAY-'.Str::ulid(),
        'user_id' => $customer->id,
        'payment_method' => 'midtrans',
        'provider' => 'midtrans',
        'status' => 'paid',
        'amount' => $eligibleBalance,
        'currency' => 'IDR',
    ]);
    $order->payments()->attach($payment->id);

    return [
        'restaurant' => $restaurant,
        'token' => $owner->createToken('phase5-concurrency')->plainTextToken,
    ];
}

function requestPairConcurrently(Restaurant $restaurant, string $token, array $requests, string $basePath): array
{
    DB::disconnect();
    $workers = [];
    $lockPipes = [];
    $lockProcess = proc_open(
        [PHP_BINARY, __FILE__, 'lock-holder', (string) $restaurant->id],
        [0 => ['pipe', 'r'], 1 => ['pipe', 'w'], 2 => ['pipe', 'w']],
        $lockPipes,
        $basePath,
    );

    if (! is_resource($lockProcess) || fgets($lockPipes[1]) !== "READY\n") {
        throw new RuntimeException('PostgreSQL lock-holder process failed to acquire the restaurant row lock.');
    }

    try {
        foreach ($requests as $request) {
            $pipes = [];
            $process = proc_open(
                [PHP_BINARY, __FILE__, 'request-worker', (string) $restaurant->id, $token, (string) $request['amount'], $request['key']],
                [0 => ['pipe', 'r'], 1 => ['pipe', 'w'], 2 => ['pipe', 'w']],
                $pipes,
                $basePath,
            );
            if (! is_resource($process) || fgets($pipes[1]) !== "READY\n") {
                throw new RuntimeException('A request worker failed to reach its start barrier.');
            }
            $workers[] = ['process' => $process, 'pipes' => $pipes];
        }

        foreach ($workers as $worker) {
            fwrite($worker['pipes'][0], "GO\n");
            fclose($worker['pipes'][0]);
        }

        $waiterPids = [];
        $deadline = microtime(true) + 20;
        do {
            $waiterPids = DB::select('select pid from pg_stat_activity where datname = current_database() and usename = current_user and pid <> pg_backend_pid() and state = ? and wait_event_type = ? and query ilike ?', [
                'active',
                'Lock',
                '%for update%',
            ]);

            if (count($waiterPids) >= 2) {
                break;
            }

            if (microtime(true) >= $deadline) {
                $sessions = DB::select('select pid, datname, usename, state, wait_event_type, wait_event, query from pg_stat_activity order by pid');
                $workerState = [];
                foreach ($workers as $worker) {
                    stream_set_blocking($worker['pipes'][1], false);
                    stream_set_blocking($worker['pipes'][2], false);
                    $workerState[] = [
                        'process' => proc_get_status($worker['process']),
                        'stdout' => stream_get_contents($worker['pipes'][1]),
                        'stderr' => stream_get_contents($worker['pipes'][2]),
                    ];
                }

                throw new RuntimeException('Two independent worker connections were not simultaneously waiting on the restaurant row lock. Sessions: '.json_encode($sessions).'; workers: '.json_encode($workerState));
            }

            usleep(50000);
        } while (true);

        fwrite($lockPipes[0], "GO\n");
        fclose($lockPipes[0]);
        if (fgets($lockPipes[1]) !== "RELEASED\n") {
            throw new RuntimeException('Lock-holder did not release the restaurant row lock.');
        }

        $responses = [];
        foreach ($workers as $worker) {
            $line = fgets($worker['pipes'][1]);
            $responses[] = $line === false ? ['http_status' => 0, 'worker_error' => stream_get_contents($worker['pipes'][2]) ?: 'Worker returned no response.'] : json_decode($line, true, flags: JSON_THROW_ON_ERROR);
            fclose($worker['pipes'][1]);
            fclose($worker['pipes'][2]);
            proc_close($worker['process']);
        }

        foreach ($responses as $response) {
            if (isset($response['worker_error'])) {
                throw new RuntimeException('Concurrency worker failed: '.$response['worker_error']);
            }
        }

        return [
            'responses' => $responses,
            'simultaneous_lock_waiter_pids' => array_map(static fn ($row) => (int) $row->pid, $waiterPids),
        ];
    } catch (Throwable $exception) {
        foreach ($workers as $worker) {
            if (is_resource($worker['pipes'][0])) {
                fwrite($worker['pipes'][0], "GO\n");
                fclose($worker['pipes'][0]);
            }
            if (is_resource($worker['process'])) {
                proc_terminate($worker['process']);
            }
        }
        if (isset($lockPipes[0]) && is_resource($lockPipes[0])) {
            fwrite($lockPipes[0], "GO\n");
            fclose($lockPipes[0]);
        }
        if (is_resource($lockProcess)) {
            proc_terminate($lockProcess);
        }

        throw $exception;
    } finally {
        foreach ($workers as $worker) {
            foreach ($worker['pipes'] as $pipe) {
                if (is_resource($pipe)) {
                    fclose($pipe);
                }
            }
        }
        foreach ($lockPipes as $pipe) {
            if (is_resource($pipe)) {
                fclose($pipe);
            }
        }
        if (is_resource($lockProcess)) {
            proc_close($lockProcess);
        }
    }
}

function expectStatuses(array $responses, array $expected, string $scenario): void
{
    $statuses = array_column($responses, 'http_status');
    sort($statuses);
    sort($expected);

    if ($statuses !== $expected) {
        throw new RuntimeException($scenario.' returned unexpected HTTP statuses: '.json_encode($statuses));
    }
}

$report = [
    'database' => $databaseInfo->database,
    'postgresql_server' => $databaseInfo->address,
    'postgresql_version' => $databaseInfo->version,
    'transport' => 'Two forked PHP processes dispatch independent requests through fresh Laravel HTTP kernels and database connections.',
    'scenarios' => [],
];

{
    $scenarioA = makeScenario(200000);
    $restaurantA = $scenarioA['restaurant'];
    $aBefore = $restaurantA->payouts()->count();
    $a = requestPairConcurrently($restaurantA, $scenarioA['token'], [
        ['amount' => 50000, 'key' => 'concurrent-same-key-001'],
        ['amount' => 50000, 'key' => 'concurrent-same-key-001'],
    ], $basePath);
    expectStatuses($a['responses'], [200, 201], 'Scenario A');
    $aIds = array_values(array_unique(array_column($a['responses'], 'payout_id')));
    $aAfter = $restaurantA->payouts()->count();
    if (count($a['simultaneous_lock_waiter_pids']) < 2 || count($aIds) !== 1 || $aAfter !== 1) {
        throw new RuntimeException('Scenario A violated same-key replay expectations.');
    }
    $report['scenarios']['A'] = $a + ['payout_count_before' => $aBefore, 'payout_count_after' => $aAfter];

    $scenarioB = makeScenario(200000);
    $restaurantB = $scenarioB['restaurant'];
    $bBefore = $restaurantB->payouts()->count();
    $b = requestPairConcurrently($restaurantB, $scenarioB['token'], [
        ['amount' => 50000, 'key' => 'concurrent-conflict-key-001'],
        ['amount' => 80000, 'key' => 'concurrent-conflict-key-001'],
    ], $basePath);
    expectStatuses($b['responses'], [201, 409], 'Scenario B');
    $bAfter = $restaurantB->payouts()->count();
    if (count($b['simultaneous_lock_waiter_pids']) < 2 || $bAfter !== 1) {
        throw new RuntimeException('Scenario B violated conflict expectations.');
    }
    $report['scenarios']['B'] = $b + ['payout_count_before' => $bBefore, 'payout_count_after' => $bAfter];

    $scenarioC = makeScenario(100000);
    $restaurantC = $scenarioC['restaurant'];
    $cBefore = $restaurantC->payouts()->count();
    $c = requestPairConcurrently($restaurantC, $scenarioC['token'], [
        ['amount' => 80000, 'key' => 'concurrent-balance-key-001'],
        ['amount' => 80000, 'key' => 'concurrent-balance-key-002'],
    ], $basePath);
    expectStatuses($c['responses'], [201, 422], 'Scenario C');
    $cAfter = $restaurantC->payouts()->count();
    $availableAfter = app(SellerEarningsService::class)->availableBalance($restaurantC->fresh());
    $paidOut = (int) $restaurantC->payouts()->sum('amount');
    if (count($c['simultaneous_lock_waiter_pids']) < 2 || $cAfter !== 1 || $paidOut > 100000 || $availableAfter !== 20000) {
        throw new RuntimeException('Scenario C overdrew or produced an unexpected payout count.');
    }
    $report['scenarios']['C'] = $c + [
        'payout_count_before' => $cBefore,
        'payout_count_after' => $cAfter,
        'committed_payout_amount' => $paidOut,
        'available_balance_after' => $availableAfter,
    ];

    echo json_encode($report, JSON_PRETTY_PRINT | JSON_THROW_ON_ERROR), PHP_EOL;
}
