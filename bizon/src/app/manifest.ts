import type { MetadataRoute } from "next";
import { brand } from "@config/brand";

// PWA manifest. Icons are added once the name and logo are final.
export default function manifest(): MetadataRoute.Manifest {
  return {
    name: brand.name,
    short_name: brand.name,
    start_url: "/",
    display: "standalone",
    background_color: brand.backgroundColor,
    theme_color: brand.themeColor,
  };
}
