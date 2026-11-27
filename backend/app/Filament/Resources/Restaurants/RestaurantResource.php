<?php

namespace App\Filament\Resources\Restaurants;

use App\Filament\Resources\Restaurants\Pages\ManageRestaurants;
use App\Models\Restaurant;
use App\Services\Restaurants\RestaurantApplicationService;
use BackedEnum;
use Filament\Actions\Action;
use Filament\Forms\Components\Textarea;
use Filament\Resources\Resource;
use Filament\Schemas\Schema;
use Filament\Support\Icons\Heroicon;
use Filament\Tables\Columns\TextColumn;
use Filament\Tables\Filters\SelectFilter;
use Filament\Tables\Table;
use Illuminate\Database\Eloquent\Builder;
use Illuminate\Database\Eloquent\SoftDeletingScope;

class RestaurantResource extends Resource
{
    protected static ?string $model = Restaurant::class;

    protected static string|BackedEnum|null $navigationIcon = Heroicon::OutlinedRectangleStack;

    protected static ?string $navigationLabel = 'Restoran';

    protected static ?string $modelLabel = 'Restoran';

    protected static ?string $pluralModelLabel = 'Restoran';

    public static function form(Schema $schema): Schema
    {
        return $schema->components([]);
    }

    public static function table(Table $table): Table
    {
        return $table
            ->columns([
                TextColumn::make('name')
                    ->label('Nama Restoran')
                    ->searchable()
                    ->sortable(),

                TextColumn::make('user.name')
                    ->label('Pemilik')
                    ->searchable(),

                TextColumn::make('user.email')
                    ->label('Email Pemilik')
                    ->searchable()
                    ->toggleable(),

                TextColumn::make('phone')
                    ->label('Nomor Telepon')
                    ->searchable()
                    ->toggleable(),

                TextColumn::make('city')
                    ->label('Kota/Kabupaten')
                    ->searchable(),

                TextColumn::make('province')
                    ->label('Provinsi')
                    ->searchable()
                    ->toggleable(),

                TextColumn::make('status')
                    ->label('Status')
                    ->badge()
                    ->color(fn (string $state): string => match ($state) {
                        'active' => 'success',
                        'pending' => 'warning',
                        'rejected' => 'danger',
                        'suspended' => 'gray',
                        default => 'gray',
                    }),

                TextColumn::make('created_at')
                    ->label('Tanggal Pengajuan')
                    ->dateTime('d M Y, H:i')
                    ->sortable(),
            ])
            ->filters([
                SelectFilter::make('status')
                    ->label('Status Pengajuan')
                    ->options([
                        'pending' => 'Menunggu',
                        'active' => 'Disetujui',
                        'rejected' => 'Ditolak',
                        'suspended' => 'Ditangguhkan',
                    ]),
            ])
            ->recordActions([
                Action::make('approve')
                    ->label('Setujui')
                    ->color('success')
                    ->requiresConfirmation()
                    ->modalHeading('Setujui pengajuan restoran?')
                    ->modalDescription('Restoran akan diaktifkan dan pemiliknya mendapatkan role restoran.')
                    ->modalSubmitActionLabel('Ya, setujui')
                    ->visible(fn (Restaurant $record): bool => $record->status === 'pending')
                    ->action(function (Restaurant $record): void {
                        app(RestaurantApplicationService::class)->approve($record);
                    }),

                Action::make('reject')
                    ->label('Tolak')
                    ->color('danger')
                    ->modalHeading('Tolak pengajuan restoran')
                    ->modalDescription('Berikan alasan penolakan yang akan disampaikan kepada pemilik restoran.')
                    ->modalSubmitActionLabel('Tolak pengajuan')
                    ->schema([
                        Textarea::make('reason')
                            ->label('Alasan Penolakan')
                            ->placeholder('Tuliskan alasan penolakan minimal 5 karakter...')
                            ->required()
                            ->minLength(5)
                            ->maxLength(2000)
                            ->rows(5),
                    ])
                    ->visible(fn (Restaurant $record): bool => $record->status === 'pending')
                    ->action(function (Restaurant $record, array $data): void {
                        app(RestaurantApplicationService::class)->reject(
                            $record,
                            $data['reason'],
                        );
                    }),
            ])
            ->defaultSort('created_at', 'desc');
    }

    public static function getEloquentQuery(): Builder
    {
        return parent::getEloquentQuery()
            ->with('user:id,name,email');
    }

    public static function getPages(): array
    {
        return [
            'index' => ManageRestaurants::route('/'),
        ];
    }

    public static function getRecordRouteBindingEloquentQuery(): Builder
    {
        return parent::getRecordRouteBindingEloquentQuery()
            ->withoutGlobalScopes([
                SoftDeletingScope::class,
            ]);
    }
}
