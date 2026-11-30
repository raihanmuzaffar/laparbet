<?php

namespace App\Filament\Resources\CourierEarnings;

use App\Filament\Resources\CourierEarnings\Pages\ManageCourierEarnings;
use App\Models\CourierEarning;
use App\Models\User;
use App\Services\CourierEarningsService;
use BackedEnum;
use Filament\Actions\Action;
use Filament\Actions\ViewAction;
use Filament\Forms\Components\Select;
use Filament\Forms\Components\Textarea;
use Filament\Forms\Components\TextInput;
use Filament\Resources\Resource;
use Filament\Schemas\Schema;
use Filament\Support\Icons\Heroicon;
use Filament\Tables\Columns\TextColumn;
use Filament\Tables\Filters\SelectFilter;
use Filament\Tables\Table;
use Illuminate\Database\Eloquent\Builder;

class CourierEarningResource extends Resource
{
    protected static ?string $model = CourierEarning::class;
    protected static string|BackedEnum|null $navigationIcon = Heroicon::OutlinedWallet;
    protected static ?string $navigationLabel = 'Earning Courier';
    protected static string|\UnitEnum|null $navigationGroup = 'Keuangan';
    protected static ?int $navigationSort = 4;

    public static function form(Schema $schema): Schema { return $schema->components([]); }

    public static function getEloquentQuery(): Builder
    {
        return parent::getEloquentQuery()->with(['courier', 'assignment.order']);
    }

    public static function table(Table $table): Table
    {
        return $table->columns([
            TextColumn::make('courier.name')->label('Kurir')->searchable(),
            TextColumn::make('assignment.order.order_number')->label('Order')->searchable(),
            TextColumn::make('kind')->badge(),
            TextColumn::make('amount')->money('IDR')->sortable(),
            TextColumn::make('status')->badge(),
            TextColumn::make('reason')->limit(40),
            TextColumn::make('created_at')->dateTime('d M Y H:i')->sortable(),
        ])->filters([
            SelectFilter::make('status')->options(array_combine(CourierEarning::STATUSES, CourierEarning::STATUSES)),
            SelectFilter::make('kind')->options(array_combine(CourierEarning::KINDS, CourierEarning::KINDS)),
        ])->recordActions([
            ViewAction::make()->schema([
                TextInput::make('courier.name')->label('Kurir')->disabled(),
                TextInput::make('amount')->label('Nominal')->disabled(),
                TextInput::make('status')->disabled(),
                Textarea::make('reason')->disabled(),
            ]),
            Action::make('adjustment')->label('Penyesuaian')->schema([
                Select::make('kind')->options(['adjustment_credit' => 'Tambah', 'adjustment_debit' => 'Kurangi'])->required(),
                TextInput::make('amount')->numeric()->minValue(1)->required(),
                Textarea::make('reason')->required()->minLength(5),
            ])->requiresConfirmation()->visible(fn (CourierEarning $record) => $record->courier !== null)->action(function (CourierEarning $record, array $data): void {
                app(CourierEarningsService::class)->createAdjustment($record->courier_id, (int) auth()->id(), $data['kind'], (int) $data['amount'], $data['reason']);
            }),
            Action::make('pay')->label('Bayar seluruh saldo')->schema([
                TextInput::make('reference')->required()->minLength(3),
                Textarea::make('note'),
            ])->requiresConfirmation()->visible(fn (CourierEarning $record) => $record->status === 'available')->action(fn (CourierEarning $record, array $data) => app(CourierEarningsService::class)->payAvailable($record->courier_id, (int) auth()->id(), null, $data['reference'], $data['note'] ?? null)),
        ])->defaultSort('created_at', 'desc');
    }

    public static function getPages(): array { return ['index' => ManageCourierEarnings::route('/')]; }
}
