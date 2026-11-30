<?php

namespace App\Services;

use App\Models\Payout;
use App\Models\PayoutAuditLog;
use App\Notifications\DomainUserNotification;
use Illuminate\Support\Facades\DB;
use Illuminate\Validation\ValidationException;

class PayoutManagementService
{
    public function transition(Payout $payout, int $adminId, string $action, ?string $note = null, ?string $reference = null): Payout
    {
        return DB::transaction(function () use ($payout, $adminId, $action, $note, $reference): Payout {
            $locked = Payout::query()->with('restaurant.user')->lockForUpdate()->findOrFail($payout->id);
            $before = $locked->status;
            $changes = match ($action) {
                'approve' => $before === 'pending' ? ['status' => 'processing', 'processed_at' => now(), 'processed_by' => $adminId] : null,
                'reject' => in_array($before, ['pending', 'processing'], true) && filled($note) ? ['status' => 'rejected', 'processed_by' => $adminId, 'rejection_reason' => $note, 'rejected_at' => now()] : null,
                'paid' => $before === 'processing' && filled($reference) ? ['status' => 'paid', 'processed_by' => $adminId, 'processed_at' => now(), 'transfer_reference' => $reference, 'admin_note' => $note] : null,
                default => null,
            };

            if ($changes === null) {
                throw ValidationException::withMessages(['status' => ['Tindakan payout tidak sesuai dengan status saat ini.']]);
            }

            $locked->update($changes);
            PayoutAuditLog::query()->create(['payout_id' => $locked->id, 'actor_id' => $adminId, 'action' => $action, 'status_before' => $before, 'status_after' => $locked->status, 'note' => $action === 'reject' ? $note : ($note ?: $reference)]);

            $messages = [
                'approve' => ['Pencairan disetujui', 'Permintaan pencairan sedang diproses oleh admin.'],
                'reject' => ['Pencairan ditolak', 'Alasan: '.$note],
                'paid' => ['Pencairan telah dibayar', 'Referensi transfer: '.$reference],
            ];
            $locked->restaurant?->user?->notify(new DomainUserNotification(['title' => $messages[$action][0], 'message' => $messages[$action][1], 'type' => 'payout_'.$action, 'resource_type' => 'payout', 'resource_id' => $locked->id]));

            return $locked->fresh(['restaurant.user', 'auditLogs.actor']);
        }, 3);
    }
}
