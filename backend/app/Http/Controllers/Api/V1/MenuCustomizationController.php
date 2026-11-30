<?php

namespace App\Http\Controllers\Api\V1;

use App\Http\Controllers\Controller;
use App\Models\MenuItem;
use App\Models\Restaurant;
use Illuminate\Http\JsonResponse;
use Illuminate\Http\Request;
use Illuminate\Support\Facades\DB;
use Illuminate\Validation\ValidationException;

class MenuCustomizationController extends Controller
{
    public function update(Request $request, Restaurant $restaurant, MenuItem $menuItem): JsonResponse
    {
        $restaurant = $request->user()->restaurants()->findOrFail($restaurant->id);
        abort_unless($menuItem->restaurant_id === $restaurant->id, 404);
        $data = $request->validate(['groups' => ['required', 'array', 'max:20'], 'groups.*.id' => ['nullable', 'integer'],
            'groups.*.name' => ['required', 'string', 'max:100'], 'groups.*.is_required' => ['sometimes', 'boolean'],
            'groups.*.min_selections' => ['sometimes', 'integer', 'min:0', 'max:20'], 'groups.*.max_selections' => ['required', 'integer', 'min:1', 'max:20'],
            'groups.*.sort_order' => ['sometimes', 'integer', 'min:0'], 'groups.*.options' => ['required', 'array', 'min:1', 'max:50'],
            'groups.*.options.*.id' => ['nullable', 'integer'], 'groups.*.options.*.name' => ['required', 'string', 'max:100'],
            'groups.*.options.*.price' => ['required', 'integer', 'min:0', 'max:100000000'], 'groups.*.options.*.is_available' => ['sometimes', 'boolean'],
            'groups.*.options.*.sort_order' => ['sometimes', 'integer', 'min:0'],]);

        DB::transaction(function () use ($data, $menuItem): void {
            foreach ($data['groups'] as $groupData) {
                $options = $groupData['options']; unset($groupData['options']);
                $id = $groupData['id'] ?? null; unset($groupData['id']);
                if (($groupData['min_selections'] ?? 0) > $groupData['max_selections']) {
                    throw ValidationException::withMessages(['groups' => 'Minimum pilihan tidak boleh melebihi maksimum.']);
                }
                if ($id) {
                    $group = $menuItem->customizationGroups()->findOrFail($id);
                    $group->update($groupData);
                } else {
                    $group = $menuItem->customizationGroups()->create($groupData);
                }
                foreach ($options as $optionData) {
                    $optionId = $optionData['id'] ?? null; unset($optionData['id']);
                    if ($optionId) $group->options()->findOrFail($optionId)->update($optionData);
                    else $group->options()->create($optionData);
                }
            }
        });
        return response()->json(['message' => 'Pilihan menu berhasil disimpan.']);
    }
}
