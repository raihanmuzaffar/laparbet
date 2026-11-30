<?php

namespace Tests\Feature\Api\V1;

use App\Models\Restaurant;
use App\Models\Review;
use App\Models\User;
use Illuminate\Foundation\Testing\RefreshDatabase;
use Tests\TestCase;

class SellerReviewTest extends TestCase
{
    use RefreshDatabase;

    private function restaurant(User $owner): Restaurant
    {
        return Restaurant::factory()->create([
            'user_id' => $owner->id,
            'status' => 'active',
        ]);
    }

    public function test_owner_can_list_reviews_with_summary(): void
    {
        $owner = User::factory()->restaurant()->create();
        $restaurant = $this->restaurant($owner);
        $customer = User::factory()->create(['name' => 'Dewi']);

        $restaurant->reviews()->create([
            'user_id' => $customer->id,
            'rating' => 5,
            'comment' => 'Enak sekali',
        ]);

        $restaurant->reviews()->create([
            'user_id' => $customer->id,
            'rating' => 3,
            'comment' => 'Lumayan',
        ]);

        $this->actingAs($owner, 'sanctum')
            ->getJson("/api/v1/restaurants/{$restaurant->id}/reviews")
            ->assertOk()
            ->assertJsonPath('data.summary.total', 2)
            ->assertJsonPath('data.summary.counts.5', 1)
            ->assertJsonPath('data.summary.counts.3', 1)
            ->assertJsonCount(2, 'data.reviews.data');
    }

    public function test_owner_can_reply_to_own_review(): void
    {
        $owner = User::factory()->restaurant()->create();
        $restaurant = $this->restaurant($owner);

        $review = $restaurant->reviews()->create([
            'rating' => 4,
            'comment' => 'Mantap',
        ]);

        $this->actingAs($owner, 'sanctum')
            ->patchJson("/api/v1/restaurants/{$restaurant->id}/reviews/{$review->id}/reply", [
                'reply' => 'Terima kasih sudah memesan.',
            ])
            ->assertOk()
            ->assertJsonPath('data.review.reply', 'Terima kasih sudah memesan.');

        $this->assertNotNull($review->fresh()->replied_at);
    }

    public function test_reply_requires_text(): void
    {
        $owner = User::factory()->restaurant()->create();
        $restaurant = $this->restaurant($owner);
        $review = $restaurant->reviews()->create(['rating' => 5]);

        $this->actingAs($owner, 'sanctum')
            ->patchJson("/api/v1/restaurants/{$restaurant->id}/reviews/{$review->id}/reply", [
                'reply' => '',
            ])
            ->assertUnprocessable()
            ->assertJsonValidationErrors('reply');
    }

    public function test_owner_cannot_read_or_reply_to_another_restaurants_review(): void
    {
        $owner = User::factory()->restaurant()->create();
        $restaurant = $this->restaurant($owner);

        $otherRestaurant = $this->restaurant(User::factory()->restaurant()->create());
        $review = $otherRestaurant->reviews()->create(['rating' => 5]);

        $this->actingAs($owner, 'sanctum')
            ->getJson("/api/v1/restaurants/{$otherRestaurant->id}/reviews")
            ->assertNotFound();

        $this->actingAs($owner, 'sanctum')
            ->patchJson("/api/v1/restaurants/{$restaurant->id}/reviews/{$review->id}/reply", [
                'reply' => 'Tidak boleh',
            ])
            ->assertNotFound();

        $this->assertNull($review->fresh()->reply);
    }

    public function test_customer_cannot_access_seller_reviews(): void
    {
        $customer = User::factory()->create();
        $restaurant = $this->restaurant(User::factory()->restaurant()->create());

        $this->actingAs($customer, 'sanctum')
            ->getJson("/api/v1/restaurants/{$restaurant->id}/reviews")
            ->assertForbidden();
    }
}
