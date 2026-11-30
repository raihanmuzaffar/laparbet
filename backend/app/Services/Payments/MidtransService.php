<?php

namespace App\Services\Payments;

use App\Models\Payment;
use App\Models\PaymentAttempt;
use Illuminate\Support\Str;
use Midtrans\Config;
use Midtrans\Snap;
use Midtrans\Transaction;
use RuntimeException;

class MidtransService
{
    public function createSnapTransaction(
        Payment $payment,
        PaymentAttempt $attempt
    ): array {
        $this->configure();

        try {
            if (! $attempt->idempotency_key) {
                throw new RuntimeException(
                    'Idempotency key untuk attempt pembayaran belum tersedia.'
                );
            }

            Config::$paymentIdempotencyKey = $attempt->idempotency_key;

            $payment->loadMissing([
                'user',
                'orders.items',
            ]);

            $itemDetails = [];
            $itemTotal = 0;

            foreach ($payment->orders as $order) {
                foreach ($order->items as $item) {
                    $price = (int) $item->unit_price;
                    $quantity = (int) $item->quantity;

                    if ($price < 0 || $quantity < 1) {
                        throw new RuntimeException(
                            'Data item pembayaran tidak valid.'
                        );
                    }

                    $itemDetails[] = [
                        'id' => 'ITEM-'.$item->id,
                        'price' => $price,
                        'quantity' => $quantity,
                        'name' => Str::limit($item->menu_name, 50, ''),
                    ];

                    $itemTotal += $price * $quantity;
                }
            }

            // Pembayaran tambahan order modification tidak dihubungkan ke
            // payment_orders karena satu order hanya memiliki payment awal.
            // Detail tetap berasal dari metadata yang dibuat server.
            if ($itemDetails === []) {
                foreach ((array) ($payment->metadata['line_items'] ?? []) as $row) {
                    $price = (int) ($row['price'] ?? -1);
                    $quantity = (int) ($row['quantity'] ?? 0);
                    if ($price < 0 || $quantity < 1 || empty($row['name'])) continue;
                    $itemDetails[] = ['id' => (string) ($row['id'] ?? 'MOD-'.$payment->id), 'price' => $price, 'quantity' => $quantity, 'name' => Str::limit((string) $row['name'], 50, '')];
                    $itemTotal += $price * $quantity;
                }
            }

            if (
                $itemDetails === [] ||
                $itemTotal !== (int) $payment->amount
            ) {
                throw new RuntimeException(
                    'Total item tidak sesuai dengan nominal pembayaran.'
                );
            }

            $customer = $payment->user;

            if (! $customer) {
                throw new RuntimeException(
                    'Data pelanggan pembayaran tidak ditemukan.'
                );
            }

            $params = [
                'transaction_details' => [
                    'order_id' => $attempt->provider_order_id,
                    'gross_amount' => (int) $payment->amount,
                ],
                'item_details' => $itemDetails,
                'customer_details' => [
                    'first_name' => Str::limit($customer->name, 50, ''),
                    'email' => $customer->email,
                ],
                'expiry' => [
                    'start_time' => ($attempt->created_at ?? now())
                        ->copy()
                        ->timezone('Asia/Jakarta')
                        ->format('Y-m-d H:i:s O'),
                    'unit' => 'hour',
                    'duration' => 24,
                ],
            ];

            $response = Snap::createTransaction($params);

            if (
                empty($response->token) ||
                empty($response->redirect_url)
            ) {
                throw new RuntimeException(
                    'Midtrans tidak mengembalikan token pembayaran.'
                );
            }

            return [
                'token' => $response->token,
                'redirect_url' => $response->redirect_url,
            ];
        } finally {
            $this->resetSdkRequestConfiguration();
        }
    }

    public function getTransactionStatus(string $orderId): object
    {
        $this->configure();

        try {
            return Transaction::status($orderId);
        } finally {
            $this->resetSdkRequestConfiguration();
        }
    }

    private function configure(): void
    {
        $serverKey = config('services.midtrans.server_key');

        if (! is_string($serverKey) || trim($serverKey) === '') {
            throw new RuntimeException(
                'Midtrans Server Key belum dikonfigurasi.'
            );
        }

        // Mulai dengan konfigurasi request yang bersih.
        Config::$curlOptions = [];
        Config::$paymentIdempotencyKey = null;

        Config::$serverKey = $serverKey;
        Config::$clientKey = config('services.midtrans.client_key');
        Config::$isProduction = (bool) config(
            'services.midtrans.is_production',
            false
        );
        Config::$isSanitized = (bool) config(
            'services.midtrans.is_sanitized',
            true
        );
        Config::$is3ds = (bool) config(
            'services.midtrans.is_3ds',
            true
        );
    }

    private function resetSdkRequestConfiguration(): void
    {
        Config::$paymentIdempotencyKey = null;
        Config::$curlOptions = [];
    }
}
