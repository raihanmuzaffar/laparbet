<?php

namespace App\Filament\Resources\CourierEarningRates;

use App\Filament\Resources\CourierEarningRates\Pages\ManageCourierEarningRates;
use App\Models\CourierEarningRate;
use BackedEnum;
use Filament\Forms\Components\DateTimePicker;
use Filament\Forms\Components\TextInput;
use Filament\Forms\Components\Toggle;
use Filament\Resources\Resource;
use Filament\Schemas\Schema;
use Filament\Support\Icons\Heroicon;
use Filament\Tables\Columns\TextColumn;
use Filament\Tables\Table;

class CourierEarningRateResource extends Resource
{
    protected static ?string $model = CourierEarningRate::class;
    protected static string|BackedEnum|null $navigationIcon = Heroicon::OutlinedCalculator;
    protected static ?string $navigationLabel = 'Tarif Courier';
    protected static string|\UnitEnum|null $navigationGroup = 'Keuangan';
    protected static ?int $navigationSort = 3;

    public static function form(Schema $schema): Schema
    {
        return $schema->components([
            TextInput::make('name')->required()->maxLength(120),
            TextInput::make('base_amount')->label('Tarif dasar')->numeric()->required()->minValue(1),
            TextInput::make('per_km_amount')->label('Tarif per km')->numeric()->required()->minValue(0),
            TextInput::make('minimum_amount')->numeric()->minValue(0),
            TextInput::make('maximum_amount')->numeric()->minValue(0),
            Toggle::make('active')->label('Aktif'),
            DateTimePicker::make('effective_from')->label('Berlaku mulai'),
        ]);
    }

    public static function table(Table $table): Table
    {
        return $table->columns([
            TextColumn::make('name')->searchable(),
            TextColumn::make('base_amount')->money('IDR'),
            TextColumn::make('per_km_amount')->money('IDR'),
            TextColumn::make('active')->badge(),
            TextColumn::make('effective_from')->dateTime('d M Y H:i'),
        ])->defaultSort('effective_from', 'desc');
    }

    public static function getPages(): array
    {
        return ['index' => ManageCourierEarningRates::route('/')];
    }
}
