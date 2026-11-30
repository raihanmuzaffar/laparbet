<?php

namespace App\Filament\Resources\Payouts;

use App\Filament\Resources\Payouts\Pages\ManagePayouts;
use App\Models\Payout;
use App\Services\PayoutManagementService;
use BackedEnum;
use Filament\Actions\Action;
use Filament\Actions\ViewAction;
use Filament\Forms\Components\DatePicker;
use Filament\Forms\Components\Textarea;
use Filament\Forms\Components\TextInput;
use Filament\Resources\Resource;
use Filament\Schemas\Schema;
use Filament\Support\Icons\Heroicon;
use Filament\Tables\Columns\TextColumn;
use Filament\Tables\Filters\SelectFilter;
use Filament\Tables\Filters\Filter;
use Filament\Tables\Table;
use Illuminate\Database\Eloquent\Builder;

class PayoutResource extends Resource
{
    protected static ?string $model = Payout::class;
    protected static string|BackedEnum|null $navigationIcon = Heroicon::OutlinedBanknotes;
    protected static ?string $navigationLabel = 'Payout Seller';
    protected static ?string $modelLabel = 'Payout';
    protected static ?string $pluralModelLabel = 'Payout Seller';
    protected static string|\UnitEnum|null $navigationGroup = 'Keuangan';
    protected static ?int $navigationSort = 2;

    public static function form(Schema $schema): Schema { return $schema->components([]); }

    public static function table(Table $table): Table
    {
        return $table->columns([
            TextColumn::make('id')->label('ID')->sortable(),
            TextColumn::make('restaurant.name')->label('Restoran')->searchable()->sortable(),
            TextColumn::make('restaurant.user.name')->label('Pemilik')->searchable(),
            TextColumn::make('amount')->label('Nominal')->money('IDR')->sortable(),
            TextColumn::make('status')->label('Status')->badge()->color(fn (string $state): string => match ($state) { 'pending' => 'warning', 'processing' => 'info', 'paid' => 'success', 'rejected' => 'danger', default => 'gray' }),
            TextColumn::make('requested_at')->label('Diajukan')->dateTime('d M Y H:i')->sortable(),
            TextColumn::make('transfer_reference')->label('Referensi Transfer')->toggleable(),
        ])->filters([
            SelectFilter::make('status')->options(array_combine(Payout::STATUSES, Payout::STATUSES)),
            Filter::make('requested_at')->schema([DatePicker::make('from')->label('Dari tanggal'), DatePicker::make('until')->label('Sampai tanggal')])->query(fn (Builder $query, array $data): Builder => $query->when($data['from'] ?? null, fn (Builder $q, string $date) => $q->whereDate('requested_at', '>=', $date))->when($data['until'] ?? null, fn (Builder $q, string $date) => $q->whereDate('requested_at', '<=', $date))),
            Filter::make('amount')->schema([TextInput::make('min')->numeric()->label('Nominal minimum'), TextInput::make('max')->numeric()->label('Nominal maksimum')])->query(fn (Builder $query, array $data): Builder => $query->when($data['min'] ?? null, fn (Builder $q, string $amount) => $q->where('amount', '>=', $amount))->when($data['max'] ?? null, fn (Builder $q, string $amount) => $q->where('amount', '<=', $amount))),
        ])
            ->recordActions([
                ViewAction::make()->label('Detail')->schema([
                    TextInput::make('id')->label('Payout ID')->disabled(),
                    TextInput::make('restaurant.name')->label('Restoran')->disabled(),
                    TextInput::make('restaurant.user.name')->label('Pemilik')->disabled(),
                    TextInput::make('amount')->label('Nominal')->disabled(),
                    TextInput::make('status')->label('Status')->disabled(),
                    TextInput::make('requested_at')->label('Waktu pengajuan')->disabled(),
                    TextInput::make('processed_at')->label('Waktu pemrosesan/pembayaran')->disabled(),
                    TextInput::make('idempotency_key')->label('Idempotency key')->disabled(),
                    TextInput::make('rejection_reason')->label('Alasan penolakan')->disabled(),
                    TextInput::make('transfer_reference')->label('Referensi transfer')->disabled(),
                    Textarea::make('auditLogs')->label('Audit trail')->formatStateUsing(fn ($record) => $record?->auditLogs->map(fn ($log) => $log->created_at.' — '.$log->action.' ('.$log->status_before.' → '.$log->status_after.') oleh '.($log->actor?->name ?? 'sistem').($log->note ? ': '.$log->note : ''))->join("\n"))->disabled()->rows(8),
                ]),
                Action::make('approve')->label('Setujui')->color('success')->requiresConfirmation()->visible(fn (Payout $record) => $record->status === 'pending')->action(fn (Payout $record) => app(PayoutManagementService::class)->transition($record, (int) auth()->id(), 'approve')),
                Action::make('reject')->label('Tolak')->color('danger')->schema([Textarea::make('reason')->label('Alasan')->required()->minLength(5)->maxLength(2000)])->visible(fn (Payout $record) => in_array($record->status, ['pending', 'processing'], true))->action(fn (Payout $record, array $data) => app(PayoutManagementService::class)->transition($record, (int) auth()->id(), 'reject', $data['reason'])),
                Action::make('paid')->label('Tandai dibayar')->color('primary')->schema([TextInput::make('reference')->label('Referensi transfer')->required()->minLength(3)->maxLength(120), Textarea::make('note')->label('Catatan')->maxLength(2000)])->visible(fn (Payout $record) => $record->status === 'processing')->action(fn (Payout $record, array $data) => app(PayoutManagementService::class)->transition($record, (int) auth()->id(), 'paid', $data['note'] ?? null, $data['reference'])),
            ])->defaultSort('requested_at', 'desc');
    }

    public static function getEloquentQuery(): Builder { return parent::getEloquentQuery()->with(['restaurant.user', 'auditLogs.actor']); }
    public static function getPages(): array { return ['index' => ManagePayouts::route('/')]; }
}
