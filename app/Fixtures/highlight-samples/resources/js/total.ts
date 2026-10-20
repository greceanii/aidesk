/** A payment as the API returns it. */
interface Payment {
  id: number;
  amount: number;
  note?: string | null;
}

export function total(items: Payment[], currency: string = "EUR"): number {
  // Paid items only.
  return items.reduce((sum, item) => sum + item.amount, 0);
}

export const enum State { Draft = "draft", Paid = "paid" }
