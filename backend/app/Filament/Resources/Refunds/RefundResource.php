<?php

namespace App\Filament\Resources\Refunds;

use App\Filament\Resources\Refunds\Pages\ManageRefunds;
use App\Models\OrderModificationRefund;
use App\Services\OrderModificationFinancialService;
use BackedEnum;
use Filament\Actions\Action;
use Filament\Actions\ViewAction;
use Filament\Forms\Components\Textarea;
use Filament\Forms\Components\TextInput;
use Filament\Resources\Resource;
use Filament\Schemas\Schema;
use Filament\Support\Icons\Heroicon;
use Filament\Tables\Columns\TextColumn;
use Filament\Tables\Filters\SelectFilter;
use Filament\Tables\Table;
use Illuminate\Database\Eloquent\Builder;

class RefundResource extends Resource
{
    protected static ?string $model = OrderModificationRefund::class;
    protected static string|BackedEnum|null $navigationIcon = Heroicon::OutlinedArrowUturnLeft;
    protected static ?string $navigationLabel = 'Refund Perubahan Order';
    protected static string|\UnitEnum|null $navigationGroup = 'Keuangan';
    protected static ?int $navigationSort = 1;
    public static function form(Schema $schema): Schema { return $schema->components([]); }
    public static function getEloquentQuery(): Builder { return parent::getEloquentQuery()->with(['modification.order.restaurant', 'payment', 'audits.actor']); }
    public static function table(Table $table): Table
    {
        return $table->columns([
            TextColumn::make('id')->label('Refund')->sortable(),
            TextColumn::make('modification.order.order_number')->label('Order')->searchable(),
            TextColumn::make('modification.order.restaurant.name')->label('Restoran')->searchable(),
            TextColumn::make('payment.payment_number')->label('Payment')->searchable(),
            TextColumn::make('amount')->label('Nominal')->money('IDR')->sortable(),
            TextColumn::make('status')->badge()->color(fn (string $state) => match ($state) { 'succeeded' => 'success', 'failed' => 'danger', 'processing' => 'info', default => 'warning' }),
            TextColumn::make('provider_reference')->label('Referensi')->toggleable(),
        ])->filters([SelectFilter::make('status')->options(array_combine(OrderModificationRefund::STATUSES, OrderModificationRefund::STATUSES))])
            ->recordActions([
                ViewAction::make()->schema([TextInput::make('modification.order.order_number')->label('Order')->disabled(), TextInput::make('amount')->label('Nominal')->disabled(), TextInput::make('status')->disabled(), Textarea::make('audits')->label('Audit')->formatStateUsing(fn ($record) => $record->audits->map(fn ($audit) => $audit->created_at.' '.$audit->from_status.' → '.$audit->to_status.' '.($audit->reference ?? '').' '.($audit->note ?? ''))->join("\n"))->disabled()->rows(8)]),
                Action::make('processing')->label('Mulai manual')->color('info')->schema([TextInput::make('reference')->label('Referensi proses')->required()->minLength(3), Textarea::make('note')->label('Catatan')->required()->minLength(3)])->visible(fn (OrderModificationRefund $record) => $record->status === 'manual_review')->action(fn (OrderModificationRefund $record, array $data) => app(OrderModificationFinancialService::class)->markRefundProcessing($record, auth()->user(), $data['reference'], $data['note'])),
                Action::make('succeeded')->label('Refund selesai')->color('success')->requiresConfirmation()->schema([TextInput::make('reference')->label('Referensi transfer/provider')->required()->minLength(3), TextInput::make('evidence')->label('Referensi bukti')->required()->minLength(3), Textarea::make('note')->label('Catatan verifikasi')->required()->minLength(3)])->visible(fn (OrderModificationRefund $record) => in_array($record->status, ['manual_review', 'processing'], true))->action(fn (OrderModificationRefund $record, array $data) => app(OrderModificationFinancialService::class)->completeManualRefund($record, auth()->user(), $data['reference'], $data['evidence'], $data['note'])),
                Action::make('failed')->label('Tandai gagal')->color('danger')->schema([Textarea::make('note')->label('Alasan gagal')->required()->minLength(3)])->visible(fn (OrderModificationRefund $record) => in_array($record->status, ['manual_review', 'processing'], true))->action(fn (OrderModificationRefund $record, array $data) => app(OrderModificationFinancialService::class)->failRefund($record, auth()->user(), $data['note'])),
            ])->defaultSort('created_at', 'desc');
    }
    public static function getPages(): array { return ['index' => ManageRefunds::route('/')]; }
}
