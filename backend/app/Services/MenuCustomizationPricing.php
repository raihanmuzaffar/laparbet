<?php

namespace App\Services;

use App\Models\MenuItem;
use Illuminate\Validation\ValidationException;

class MenuCustomizationPricing
{
    /** @return array{unit_price:int,snapshot:array,hash:string} */
    public function resolve(MenuItem $menu, array $optionIds, bool $allowUnavailable = false): array
    {
        $groups = $menu->customizationGroups()->with('options')->get();
        $uniqueIds = collect($optionIds)->map(fn ($id) => (int) $id)->unique()->values();
        if ($uniqueIds->count() !== count($optionIds)) {
            throw ValidationException::withMessages(['customization_option_ids' => 'Pilihan kustomisasi duplikat tidak diizinkan.']);
        }

        $options = $groups->flatMap->options->keyBy('id');
        if ($uniqueIds->diff($options->keys())->isNotEmpty()) {
            throw ValidationException::withMessages(['customization_option_ids' => 'Pilihan tidak tersedia untuk menu ini.']);
        }

        $selected = $options->only($uniqueIds->all());
        if (! $allowUnavailable && $selected->contains(fn ($option) => ! $option->is_available)) {
            throw ValidationException::withMessages(['customization_option_ids' => 'Salah satu pilihan sudah habis atau tidak tersedia.']);
        }

        $snapshot = [];
        foreach ($groups as $group) {
            $inGroup = $selected->where('group_id', $group->id)->values();
            $count = $inGroup->count();
            $minimum = max((int) $group->min_selections, $group->is_required ? 1 : 0);
            if ($count < $minimum || $count > (int) $group->max_selections) {
                throw ValidationException::withMessages(['customization_option_ids' => "Pilihan pada grup {$group->name} belum memenuhi batas."]);
            }
            if ($count) {
                $snapshot[] = [
                    'group_id' => $group->id,
                    'group_name' => $group->name,
                    'options' => $inGroup->map(fn ($option) => [
                        'id' => $option->id,
                        'name' => $option->name,
                        'price' => (int) $option->price,
                    ])->all(),
                ];
            }
        }

        $extra = collect($snapshot)->flatMap(fn ($group) => $group['options'])->sum('price');
        sort($optionIds);
        return ['unit_price' => (int) $menu->price + $extra, 'snapshot' => $snapshot, 'hash' => hash('sha256', implode(',', $optionIds))];
    }
}
