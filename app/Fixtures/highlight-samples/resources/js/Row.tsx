import { total } from "./total";

export function Row({ title, items }: { title: string; items: number[] }) {
  return <div className="row" title={title}>{total(items)} paid</div>;
}
