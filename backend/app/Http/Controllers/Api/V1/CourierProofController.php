<?php

namespace App\Http\Controllers\Api\V1;

use App\Http\Controllers\Controller;
use App\Models\DeliveryAssignment;
use App\Models\DeliveryProof;
use Illuminate\Http\JsonResponse;
use Illuminate\Http\Request;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Facades\Storage;

class CourierProofController extends Controller
{
    public function store(Request $request, DeliveryAssignment $assignment): JsonResponse
    {
        $request->validate([
            'proof' => ['required', 'file', 'image', 'mimes:jpeg,jpg,png,webp', 'max:10240'],
        ]);
        $file = $request->file('proof');
        abort_unless($file?->isValid(), 422, 'File bukti tidak valid.');
        $proof = DB::transaction(function () use ($request, $assignment, $file): DeliveryProof {
            $locked = DeliveryAssignment::query()->with('order')->whereKey($assignment->id)->lockForUpdate()->firstOrFail();
            abort_unless((int) $locked->courier_id === (int) $request->user()->id, 404);
            abort_unless($locked->status === 'on_the_way' && $locked->order?->status === 'on_the_way', 409, 'Bukti hanya dapat diunggah selama pengantaran berlangsung.');
            $existing = $locked->proof()->first();
            if ($existing) return $existing;
            $path = Storage::disk('local')->putFile('private/courier-proofs/'.now()->format('Y/m'), $file);
            if (! $path) abort(500, 'Bukti pengantaran gagal disimpan.');
            try {
                return DeliveryProof::query()->create([
                    'delivery_assignment_id' => $locked->id,
                    'order_id' => $locked->order_id,
                    'courier_id' => $request->user()->id,
                    'storage_path' => $path,
                    'mime_type' => $file->getMimeType() ?: 'application/octet-stream',
                    'file_size' => (int) $file->getSize(),
                    'uploaded_at' => now(),
                ]);
            } catch (\Throwable $exception) {
                Storage::disk('local')->delete($path);
                throw $exception;
            }
        }, 3);

        return response()->json(['message' => 'Bukti pengantaran berhasil diunggah.', 'data' => ['proof' => $proof]], $proof->wasRecentlyCreated ? 201 : 200);
    }

    public function downloadForCustomer(Request $request, DeliveryAssignment $assignment)
    {
        abort_unless((int) $assignment->order()->value('user_id') === (int) $request->user()->id, 404);
        return $this->download($assignment);
    }

    public function downloadForCourier(Request $request, DeliveryAssignment $assignment)
    {
        abort_unless((int) $assignment->courier_id === (int) $request->user()->id, 404);
        return $this->download($assignment);
    }

    public function downloadForAdmin(Request $request, DeliveryAssignment $assignment)
    {
        abort_unless($request->user()->hasRole('admin'), 403);
        return $this->download($assignment);
    }

    private function download(DeliveryAssignment $assignment)
    {
        $proof = $assignment->proof()->firstOrFail();
        abort_unless(Storage::disk('local')->exists($proof->storage_path), 404);

        return response()->streamDownload(
            fn () => print Storage::disk('local')->get($proof->storage_path),
            'delivery-proof-'.$assignment->id.'.'.$this->extension($proof->mime_type),
            ['Content-Type' => $proof->mime_type, 'Cache-Control' => 'private, max-age=300'],
        );
    }

    private function extension(string $mime): string
    {
        return match ($mime) {
            'image/png' => 'png',
            'image/webp' => 'webp',
            default => 'jpg',
        };
    }
}
