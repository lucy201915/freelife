import type { BillingPeriod, ServiceType } from "./supabase";
import { TIER_LABEL, fmt } from "./theme";

export const RECOMMENDED_SEARCH_TAGS = [
  "各國市場諮詢",
  "社群代操與短影音",
  "品牌識別與平面設計",
  "網站與一頁式建置",
  "新聞稿與商業文案",
  "廣告投放與 SEO",
  "B2B 開發與名單建置",
  "簡報與募資 Pitch Deck",
  "AI 自動化與工具導入",
] as const;

export type ConsultMode = "single" | "triple";

export const SERVICE_TYPES: { id: ServiceType; label: string; hint: string }[] = [
  { id: "consult", label: "90 分鐘諮詢", hint: "可只刊登一個一次性諮詢方案，例如 1 小時 NT$888；也可以改成三級方案。" },
  { id: "package", label: "標準專案包", hint: "三個一次性方案：Basic、Standard、Premium。" },
  { id: "retainer", label: "月費顧問", hint: "以一個每月方案為主，可再加選填的首次單買試做。" },
];

export const SERVICE_TYPE_LABEL: Record<ServiceType, string> = {
  consult: "90 分鐘諮詢",
  package: "專案包",
  retainer: "月費顧問",
};

export function serviceTypeOf(value: unknown): ServiceType {
  if (value === "consult" || value === "package" || value === "retainer") return value;
  return "package";
}

export function billingOf(value: unknown): BillingPeriod {
  return value === "monthly" ? "monthly" : "one_time";
}

export function searchTagsOf(value: unknown): string[] {
  if (!Array.isArray(value)) return [];
  const tags: string[] = [];
  for (const item of value) {
    const tag = String(item ?? "").trim();
    if (!tag || tags.includes(tag)) continue;
    tags.push(tag);
    if (tags.length >= 5) break;
  }
  return tags;
}

/**
 * Tag-chip match. A chip matches only when `search_tags` contains that exact tag.
 * Services with no tags do not match. Free-text search (`?q=`, homepage search)
 * is a separate path and still matches title, description, and other text.
 */
export function serviceMatchesSearchTag(
  service: { search_tags?: unknown },
  tag: string,
): boolean {
  const wanted = tag.trim();
  if (!wanted) return true;
  return searchTagsOf(service.search_tags).includes(wanted);
}

/** Use an explicit billing field. Older payloads omit it; a retainer basic plan is monthly. */
export function planPeriod(serviceType: ServiceType, pkg: { tier?: string; billing_period?: unknown }): BillingPeriod {
  if (pkg.billing_period === "monthly" || pkg.billing_period === "one_time") return pkg.billing_period;
  if (serviceType === "retainer" && pkg.tier === "basic") return "monthly";
  return "one_time";
}

export function buyerPlanLabel(
  serviceType: ServiceType,
  pkg: { tier: string; name?: string },
  packageCount: number,
): string {
  if (serviceType === "retainer") {
    if (pkg.tier === "standard") return "首次單買試做";
    if (pkg.tier === "basic") return "正式月費顧問";
  }
  if (serviceType === "consult" && packageCount <= 1) {
    const name = pkg.name?.trim();
    return name || "單一諮詢方案";
  }
  return TIER_LABEL[pkg.tier] || pkg.tier;
}

/** Card and list price. A monthly retainer is a single plan, so it drops「起」. */
export function formatStartingPrice(price: number | null | undefined, period: BillingPeriod | undefined): string {
  if (price == null || !Number.isFinite(price) || price <= 0) return "查看方案";
  if (period === "monthly") return `${fmt(price)} /月`;
  return `${fmt(price)} 起`;
}

export function formatPlanPrice(price: number, period: BillingPeriod | undefined): string {
  if (period === "monthly") return `${fmt(price)} /月`;
  return fmt(price);
}
