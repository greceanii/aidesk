// Loads the payment history of a user.
export async function loadHistory(userId, limit = 20) {
  const response = await fetch(`/billing/history/${userId}?limit=${limit}`);
  if (!response.ok) {
    throw new Error("Request failed: " + response.status);
  }
  const data = await response.json();
  return data.items.filter((item) => item.amount > 1.5).map((item) => ({ ...item, seen: true }));
}

class Store extends Base {
  #count = 0;
  static default = null;
  increment() { this.#count += 1; return this; }
}
