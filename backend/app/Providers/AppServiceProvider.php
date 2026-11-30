<?php

namespace App\Providers;

use App\Models\DeliveryAssignment;
use App\Models\Order;
use App\Models\Payment;
use App\Models\Payout;
use Illuminate\Notifications\DatabaseNotification;
use App\Observers\DeliveryAssignmentObserver;
use App\Observers\OrderObserver;
use App\Observers\PaymentObserver;
use App\Observers\PayoutObserver;
use Illuminate\Support\ServiceProvider;
use Illuminate\Cache\RateLimiting\Limit;
use Illuminate\Http\Request;
use Illuminate\Support\Facades\RateLimiter;

class AppServiceProvider extends ServiceProvider
{
    /**
     * Register any application services.
     */
    public function register(): void
    {
        //
    }

    /**
     * Bootstrap any application services.
     */
    public function boot(): void
    {
        RateLimiter::for('courier-claim', function (Request $request): array {
            return [
                Limit::perMinute(5)->by('ip:'.$request->ip()),
                Limit::perMinute(10)->by('token:'.hash('sha256', (string) ($request->input('token') ?? $request->input('recovery_token')))),
            ];
        });
        RateLimiter::for('courier-activation', function (Request $request): array {
            return [
                Limit::perMinute(5)->by('ip:'.$request->ip()),
                Limit::perMinute(10)->by('token:'.hash('sha256', (string) $request->input('activation_token'))),
            ];
        });
        Order::observe(OrderObserver::class);
        Payment::observe(PaymentObserver::class);
        DeliveryAssignment::observe(DeliveryAssignmentObserver::class);
        Payout::observe(PayoutObserver::class);
        DatabaseNotification::created(function (DatabaseNotification $notification): void {
            if ($notification->notifiable_type === \App\Models\User::class) {
                \App\Jobs\SendFcmNotification::dispatch($notification->getKey())->afterCommit();
            }
        });
    }
}
