<?php

use App\Http\Controllers\Api\V1\AdminCourierController;
use App\Http\Controllers\Api\V1\AdminPaymentController;
use App\Http\Controllers\Api\V1\AdminPayoutController;
use App\Http\Controllers\Api\V1\AdminReconciliationController;
use App\Http\Controllers\Api\V1\AdminRestaurantController;
use App\Http\Controllers\Api\V1\AuthController;
use App\Http\Controllers\Api\V1\CartController;
use App\Http\Controllers\Api\V1\ChatController;
use App\Http\Controllers\Api\V1\CheckoutController;
use App\Http\Controllers\Api\V1\CourierAssignmentController;
use App\Http\Controllers\Api\V1\CourierApplicationController;
use App\Http\Controllers\Api\V1\CourierProfileController;
use App\Http\Controllers\Api\V1\CourierTrackingController;
use App\Http\Controllers\Api\V1\CourierProofController;
use App\Http\Controllers\Api\V1\CourierEarningsController;
use App\Http\Controllers\Api\V1\AdminCourierEarningsController;
use App\Http\Controllers\Api\V1\CustomerOrderController;
use App\Http\Controllers\Api\V1\CustomerAddressController;
use App\Http\Controllers\Api\V1\OrderModificationController;
use App\Http\Controllers\Api\V1\MidtransWebhookController;
use App\Http\Controllers\Api\V1\NotificationController;
use App\Http\Controllers\Api\V1\DevicePushTokenController;
use App\Http\Controllers\Api\V1\MenuCustomizationController;
use App\Http\Controllers\Api\V1\PaymentController;
use App\Http\Controllers\Api\V1\PaymentHistoryController;
use App\Http\Controllers\Api\V1\PublicCatalogController;
use App\Http\Controllers\Api\V1\RestaurantController;
use App\Http\Controllers\Api\V1\RestaurantEarningsController;
use App\Http\Controllers\Api\V1\RestaurantMenuController;
use App\Http\Controllers\Api\V1\RestaurantDistanceController;
use App\Http\Controllers\Api\V1\RestaurantOrderController;
use App\Http\Controllers\Api\V1\SellerAnalyticsController;
use App\Http\Controllers\Api\V1\RestaurantReviewController;
use Illuminate\Support\Facades\Route;

Route::prefix('v1')->name('api.v1.')->group(function (): void {
    Route::prefix('public')
        ->name('public.')
        ->controller(PublicCatalogController::class)
        ->group(function (): void {
            Route::get('/restaurants', 'restaurants')
                ->name('restaurants.index');

            Route::get('/restaurants/{restaurant}', 'showRestaurant')
                ->name('restaurants.show');

            Route::get('/restaurants/{restaurant}/menu-items', 'restaurantMenus')
                ->name('restaurants.menu-items');
            Route::get('/menu-items/{menuItem}/customizations', 'menuCustomizations')->name('menu-items.customizations');

            Route::get('/restaurants/{restaurant}/distance', [RestaurantDistanceController::class, 'show'])->middleware('throttle:20,1')->name('restaurants.distance');

            Route::get('/menu-categories', 'categories')
                ->name('menu-categories.index');

            Route::get('/media/{path}', 'media')
                ->where('path', '.*')
                ->name('media.show');
        });

    Route::prefix('auth')->name('auth.')->group(function (): void {
        Route::middleware('throttle:5,1')->group(function (): void {
            Route::post('/register', [AuthController::class, 'register'])
                ->name('register');

            Route::post('/login', [AuthController::class, 'login'])
                ->name('login');
        });

        Route::middleware('auth:sanctum')->group(function (): void {
            Route::get('/me', [AuthController::class, 'me'])
                ->name('me');

            Route::post('/logout', [AuthController::class, 'logout'])
                ->name('logout');
        });
    });

    Route::middleware(['auth:sanctum', 'role:courier'])
        ->prefix('courier')
        ->name('courier.')
        ->controller(CourierProfileController::class)
        ->group(function (): void {
            Route::get('/profile', 'show')->name('profile.show');
            Route::post('/profile', 'store')->name('profile.store');
            Route::patch('/profile', 'update')->name('profile.update');
            Route::patch('/availability', 'updateAvailability')->name('availability.update');
        });

    Route::middleware(['auth:sanctum', 'role:courier'])
        ->prefix('courier/assignments')
        ->name('courier.assignments.')
        ->controller(CourierAssignmentController::class)
        ->group(function (): void {
            Route::get('/summary', 'summary')->name('summary');
            Route::get('/', 'index')->name('index');
            Route::patch('/{assignment}/accept', 'accept')->name('accept');
            Route::patch('/{assignment}/reject', 'reject')->name('reject');
            Route::patch('/{assignment}/pickup', 'pickup')->name('pickup');
            Route::patch('/{assignment}/start-delivery', 'startDelivery')->name('start-delivery');
            Route::patch('/{assignment}/complete', 'complete')->name('complete');
            Route::post('/{assignment}/location', [CourierTrackingController::class, 'update'])->middleware('throttle:12,1')->name('location.update');
            Route::post('/{assignment}/proof', [CourierProofController::class, 'store'])->name('proof.store');
            Route::get('/{assignment}/proof/file', [CourierProofController::class, 'downloadForCourier'])->name('proof.file');
        });

    Route::middleware(['auth:sanctum', 'role:courier'])
        ->prefix('courier/earnings')->name('courier.earnings.')
        ->controller(CourierEarningsController::class)
        ->group(function (): void {
            Route::get('/summary', 'summary')->name('summary');
            Route::get('/', 'index')->name('index');
            Route::get('/payments', 'payments')->name('payments');
        });

    Route::middleware('auth:sanctum')
        ->prefix('courier/applications')
        ->controller(CourierApplicationController::class)
        ->group(function (): void {
            Route::get('/', 'mine')->name('courier.applications.mine');
            Route::patch('/{application}/confirm', 'confirm')->name('courier.applications.confirm');
        });
    Route::middleware('throttle:courier-claim')->post('/courier/applications/claim', [CourierApplicationController::class, 'claim'])->name('courier.applications.claim');
    Route::middleware('throttle:courier-claim')->post('/courier/applications/resume', [CourierApplicationController::class, 'resume'])->name('courier.applications.resume');
    Route::middleware('throttle:courier-activation')->post('/courier/applications/{application}/activate', [CourierApplicationController::class, 'activate'])->name('courier.applications.activate');
    Route::middleware(['auth:sanctum', 'throttle:courier-claim'])
        ->post('/courier/applications/claim-existing', [CourierApplicationController::class, 'claimExisting'])
        ->name('courier.applications.claim-existing');

    Route::middleware(['auth:sanctum', 'role:customer'])->get('/orders/{order}/tracking', [CourierTrackingController::class, 'show'])->name('orders.tracking');
    Route::middleware(['auth:sanctum', 'role:customer'])->get('/delivery-assignments/{assignment}/proof/file', [CourierProofController::class, 'downloadForCustomer'])->name('orders.proof.file');

    Route::middleware(['auth:sanctum', 'role:customer'])
        ->prefix('cart')
        ->name('cart.')
        ->controller(CartController::class)
        ->group(function (): void {
            Route::get('/', 'index')->name('index');
            Route::post('/items', 'store')->name('items.store');
            Route::patch('/items/{cartItem}', 'update')->name('items.update');
            Route::delete('/items/{cartItem}', 'destroy')->name('items.destroy');
            Route::delete('/', 'clear')->name('clear');
        });

    Route::post('/webhooks/midtrans', [MidtransWebhookController::class, 'handle'])
        ->name('webhooks.midtrans');

    Route::middleware(['auth:sanctum', 'role:customer'])
        ->prefix('payments')
        ->name('payments.')
        ->controller(PaymentHistoryController::class)
        ->group(function (): void {
            Route::get('/', 'index')->name('index');
            Route::get('/{payment}', 'show')->name('show');
        });

    Route::middleware(['auth:sanctum', 'role:customer'])
        ->post('/payments/{payment}/initialize', [PaymentController::class, 'initialize'])
        ->name('payments.initialize');

    Route::middleware(['auth:sanctum', 'role:customer'])
        ->get('/payments/{payment}/status', [PaymentController::class, 'status'])
        ->name('payments.status');

    Route::post('/checkout', [CheckoutController::class, 'store'])
        ->middleware(['auth:sanctum', 'role:customer'])
        ->name('checkout.store');

    Route::middleware(['auth:sanctum', 'role:customer'])
        ->prefix('orders')
        ->name('orders.')
        ->controller(CustomerOrderController::class)
        ->group(function (): void {
            Route::get('/', 'index')->name('index');
            Route::get('/{order}', 'show')->name('show');
        });

    Route::middleware(['auth:sanctum', 'role:customer'])->prefix('addresses')->controller(CustomerAddressController::class)->group(function (): void {
        Route::get('/', 'index')->name('addresses.index');
        Route::post('/', 'store')->name('addresses.store');
        Route::patch('/{address}', 'update')->name('addresses.update');
        Route::delete('/{address}', 'destroy')->name('addresses.destroy');
    });
    Route::middleware(['auth:sanctum'])->get('/orders/{order}/modifications', [OrderModificationController::class, 'index'])->name('orders.modifications.index');
    Route::middleware(['auth:sanctum', 'role:customer'])->post('/orders/{order}/modifications/{modification}/respond', [OrderModificationController::class, 'respond'])->name('orders.modifications.respond');

    Route::middleware('auth:sanctum')
        ->prefix('chat')
        ->controller(ChatController::class)
        ->group(function (): void {
            Route::get('/conversations', 'conversations')->middleware('throttle:60,1')->name('chat.conversations');
        });

    Route::middleware('auth:sanctum')
        ->prefix('orders/{order}/chat')
        ->name('orders.chat.')
        ->controller(ChatController::class)
        ->group(function (): void {
            Route::get('/', 'index')->name('index');
            Route::post('/messages', 'store')->middleware('throttle:30,1')->name('messages.store');
            Route::post('/read', 'readReceipt')->name('read');
            Route::post('/delivered', 'deliveredReceipt')->name('delivered');
            Route::post('/typing', 'typing')->middleware('throttle:30,1')->name('typing');
        });

    Route::middleware('auth:sanctum')->group(function (): void {
        Route::prefix('notifications')
            ->name('notifications.')
            ->controller(NotificationController::class)
            ->group(function (): void {
                Route::get('/', 'index')->name('index');
                Route::patch('/read-all', 'markAllRead')->name('read-all');
                Route::patch('/{notificationId}/read', 'markRead')->name('read');
            });
        Route::put('/device-tokens/fcm', [DevicePushTokenController::class, 'store'])->name('device-tokens.fcm.store');
        Route::delete('/device-tokens/fcm', [DevicePushTokenController::class, 'destroy'])->name('device-tokens.fcm.destroy');

        Route::post('/restaurants/applications', [RestaurantController::class, 'store'])
            ->middleware('role:customer,restaurant')
            ->name('restaurants.applications.store');

        Route::middleware('role:restaurant')
            ->prefix('restaurants')
            ->name('restaurants.')
            ->group(function (): void {
                Route::get('/', [RestaurantController::class, 'index'])
                    ->name('index');

                Route::get('/{restaurant}', [RestaurantController::class, 'show'])
                    ->name('show');

                Route::match(['put', 'patch'], '/{restaurant}', [RestaurantController::class, 'update'])
                    ->name('update');

                Route::prefix('/{restaurant}/orders')
                    ->name('orders.')
                    ->controller(RestaurantOrderController::class)
                    ->group(function (): void {
                        Route::get('/', 'index')->name('index');
                        Route::get('/{order}', 'show')->name('show');
                        Route::post('/{order}/modifications', [OrderModificationController::class, 'store'])->name('modifications.store');
                        Route::patch('/{order}/confirm', 'confirm')->name('confirm');
                        Route::patch('/{order}/reject', 'reject')->name('reject');
                        Route::patch('/{order}/preparing', 'preparing')->name('preparing');
                        Route::patch('/{order}/ready', 'ready')->name('ready');
                        Route::patch('/{order}/pickup-complete', 'pickupComplete')->name('pickup-complete');
                        Route::patch('/{order}/start-delivery', 'startDelivery')->name('start-delivery');
                        Route::patch('/{order}/delivery-complete', 'deliveryComplete')->name('delivery-complete');
                    });

                Route::prefix('/{restaurant}/menu-items')
                    ->name('menu-items.')
                    ->controller(RestaurantMenuController::class)
                    ->group(function (): void {
                        Route::get('/', 'index')->name('index');
                        Route::post('/', 'store')->name('store');
                        Route::get('/{menuItem}', 'show')->name('show');
                        Route::patch('/{menuItem}', 'update')->name('update');
                        Route::delete('/{menuItem}', 'destroy')->name('destroy');
                    });

                Route::put('/{restaurant}/menu-items/{menuItem}/customization-groups', [MenuCustomizationController::class, 'update'])
                    ->name('menu-items.customization-groups.update');

                Route::get('/{restaurant}/reviews', [RestaurantReviewController::class, 'index'])
                    ->name('reviews.index');

                Route::patch('/{restaurant}/reviews/{review}/reply', [RestaurantReviewController::class, 'reply'])
                    ->name('reviews.reply');

                Route::get('/{restaurant}/earnings', [RestaurantEarningsController::class, 'summary'])
                    ->name('earnings.summary');

                Route::get('/{restaurant}/analytics', [SellerAnalyticsController::class, 'show'])
                    ->name('analytics.show');

                Route::post('/{restaurant}/payouts', [RestaurantEarningsController::class, 'withdraw'])
                    ->name('payouts.store');

                Route::get('/{restaurant}/couriers', [CourierApplicationController::class, 'sellerIndex'])
                    ->name('couriers.index');
                Route::post('/{restaurant}/couriers', [CourierApplicationController::class, 'sellerStore'])
                    ->name('couriers.store');
                Route::get('/{restaurant}/couriers/{application}', [CourierApplicationController::class, 'sellerShow'])
                    ->name('couriers.show');
                Route::post('/{restaurant}/couriers/{application}/cancel', [CourierApplicationController::class, 'sellerCancel'])
                    ->name('couriers.cancel');

            });

        Route::middleware('role:admin')
            ->prefix('admin/payments')
            ->name('admin.payments.')
            ->controller(AdminPaymentController::class)
            ->group(function (): void {
                Route::get('/', 'index')->name('index');
                Route::get('/{payment}', 'show')->name('show');
            });

        Route::middleware('role:admin')->prefix('admin/payouts')->name('admin.payouts.')->controller(AdminPayoutController::class)->group(function (): void {
            Route::get('/overview', 'overview')->name('overview');
            Route::get('/', 'index')->name('index');
            Route::get('/{payout}', 'show')->name('show');
            Route::post('/{payout}/{action}', 'action')->whereIn('action', ['approve', 'reject', 'paid'])->name('action');
        });

        Route::middleware('role:admin')->prefix('admin/reconciliation')->name('admin.reconciliation.')->controller(AdminReconciliationController::class)->group(function (): void {
            Route::get('/', 'index')->name('index');
            Route::post('/review', 'review')->name('review');
        });

        Route::middleware('role:admin')->prefix('admin/courier-earnings')->name('admin.courier-earnings.')->controller(AdminCourierEarningsController::class)->group(function (): void {
            Route::get('/', 'index')->name('index');
            Route::post('/{courier}/adjustment', 'adjustment')->name('adjustment');
            Route::post('/{courier}/pay', 'pay')->name('pay');
        });
        Route::middleware('role:admin')->get('/admin/delivery-assignments/{assignment}/proof/file', [CourierProofController::class, 'downloadForAdmin'])->name('admin.orders.proof.file');

        Route::middleware('role:admin')
            ->prefix('admin')
            ->name('admin.')
            ->controller(AdminCourierController::class)
            ->group(function (): void {
                Route::get('/couriers', 'index')->name('couriers.index');
                Route::get('/couriers/{courier}', 'show')->name('couriers.show');
                Route::patch('/couriers/{courier}/verify', 'verify')->name('couriers.verify');
                Route::patch('/couriers/{courier}/revoke', 'revoke')->name('couriers.revoke');
                Route::get('/delivery-orders', 'deliveryOrders')->name('delivery-orders.index');
                Route::post('/orders/{order}/assign-courier', 'assignCourier')->name('orders.assign-courier');
            });

        Route::middleware('role:admin')
            ->prefix('admin/courier-applications')
            ->name('admin.courier-applications.')
            ->controller(CourierApplicationController::class)
            ->group(function (): void {
                Route::get('/', 'adminIndex')->name('index');
                Route::patch('/{application}/approve', 'adminApprove')->name('approve');
                Route::patch('/{application}/reject', 'adminReject')->name('reject');
            });

        Route::middleware('role:admin')
            ->prefix('admin/restaurants')
            ->name('admin.restaurants.')
            ->group(function (): void {
                Route::get('/applications', [AdminRestaurantController::class, 'index'])
                    ->name('applications.index');

                Route::patch('/{restaurant}/approve', [AdminRestaurantController::class, 'approve'])
                    ->name('approve');

                Route::patch('/{restaurant}/reject', [AdminRestaurantController::class, 'reject'])
                    ->name('reject');
            });
    });
});
