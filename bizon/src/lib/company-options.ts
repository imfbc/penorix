/** Closed vocabularies for company tags. Must match public.company_tag_kind() in the database. */
export const ROLE_TAGS = [
  "manufacturer",
  "wholesaler",
  "distributor",
  "importer",
  "exporter",
  "retailer",
  "agent",
] as const;
export const SHIPPING_TAGS = ["ship_regional", "ship_national", "ship_international"] as const;
export const FACILITY_TAGS = ["warehouse", "cold_storage", "own_factory"] as const;
export const TERMS_TAGS = [
  "sample_available",
  "incoterm_exw",
  "incoterm_fob",
  "incoterm_cif",
  "incoterm_ddp",
] as const;

export const ALL_TAGS: readonly string[] = [
  ...ROLE_TAGS,
  ...SHIPPING_TAGS,
  ...FACILITY_TAGS,
  ...TERMS_TAGS,
];

export const SIZE_TIERS = ["scout", "ranger", "captain", "titan"] as const;
export type SizeTier = (typeof SIZE_TIERS)[number];
