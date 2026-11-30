<x-filament-panels::page>
    <x-filament::section>
        <p class="text-sm text-gray-600">Pemeriksaan ini hanya membaca transaksi keuangan. Tandai temuan setelah pemeriksaan manual; data payment, order, earnings, dan payout tidak diubah.</p>
    </x-filament::section>
    @forelse ($this->findings() as $finding)
        <x-filament::section :heading="$finding['type'].' — '.$finding['subject']">
            <p class="text-sm">{{ $finding['detail'] }}</p>
            @if ($finding['review']?->reviewed_at)
                <p class="mt-2 text-sm text-success-600">Diperiksa {{ $finding['review']->reviewed_at }} oleh {{ $finding['review']->reviewed_by }}: {{ $finding['review']->note }}</p>
                <ul class="mt-2 list-disc pl-5 text-xs text-gray-600">
                    @foreach ($finding['review']->events as $event)
                        <li>{{ $event->created_at }} — {{ $event->actor?->name ?? 'Admin' }}: {{ $event->note }}</li>
                    @endforeach
                </ul>
            @else
                <form wire:submit="markReviewed('{{ $finding['key'] }}')" class="mt-3 flex gap-3">
                    <input wire:model="note" class="fi-input-wrp flex-1 rounded-lg border-gray-300" placeholder="Catatan pemeriksaan wajib" required minlength="3">
                    <x-filament::button type="submit">Tandai diperiksa</x-filament::button>
                </form>
            @endif
        </x-filament::section>
    @empty
        <x-filament::section><p class="text-sm">Tidak ada temuan yang terdeteksi saat ini.</p></x-filament::section>
    @endforelse
</x-filament-panels::page>
