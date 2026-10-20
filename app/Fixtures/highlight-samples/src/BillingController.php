<?php

declare(strict_types=1);

namespace App\Http\Controllers;

use App\Models\Payment;
use Illuminate\Http\JsonResponse;

/**
 * The billing history of the signed-in user.
 *
 * @see Payment
 */
#[Route('/billing/history', methods: ['GET'])]
final class BillingController extends Controller
{
    public const PAGE_SIZE = 20;

    private bool $strict = true;

    // Newest payments first.
    public function history(Request $request, int $limit = self::PAGE_SIZE): JsonResponse
    {
        $payments = Payment::query()
            ->where('user_id', $request->user()->id)
            ->where("amount", '>', 1.5)
            ->latest()
            ->paginate($limit);

        if ($payments->isEmpty() && $this->strict) {
            throw new \RuntimeException("No payments for {$request->user()->name}\n");
        }

        return response()->json(['data' => $payments, 'ok' => true, 'next' => null]);
    }
}
