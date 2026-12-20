#pragma once
// These circles suppress decisions, never infer a country from a coordinate.
// Include both approaches and uncertainty, not just the point of entry.
// They are approximate and do not represent the complete border.
static inline _Bool nearCrossing(Coordinate p, double accuracy) {
    static const struct { double lat, lon, radius; } sites[] = {
        {22.5039,113.9447,880}, // Shenzhen Bay port
        {22.4930,113.9500,980}, // Western Corridor
        {22.4815,113.9560,980},
        {22.4714,113.9606,980},
        {22.5182,114.0650,820}, // Futian / Lok Ma Chau
        {22.5145,114.0655,680},
        {22.5207,114.0750,980}, // Huanggang
        {22.5146,114.0790,780},
        {22.5322,114.1133,760}, // Luohu / Lo Wu
        {22.5289,114.1183,680},
        {22.5370,114.1294,860}, // Man Kam To
        {22.5410,114.1313,740},
        {22.5543,114.1524,880}, // Heung Yuen Wai / Liantang
        {22.5570,114.1580,760},
        {22.5491,114.2233,920}, // Sha Tau Kok
        {22.5464,114.2302,710},
        {22.3036,114.1650,510}  // West Kowloon co-location area
    };
    for (unsigned i=0; i<sizeof sites/sizeof sites[0]; ++i) {
        double y=(p.latitude-sites[i].lat)*110000;
        double x=(p.longitude-sites[i].lon)*102000;
        double r=sites[i].radius+accuracy;
        if (x*x+y*y <= r*r) return 1;
    }
    return 0;
}


static inline _Bool eligibleFix(Coordinate p,double a) {
    return a>0 && a<=80 && p.latitude>=22.1 && p.latitude<=22.92 &&
        p.longitude>=113.65 && p.longitude<=114.68 && !nearCrossing(p,a);
}
static inline _Bool stableFixes(double dt, double distance, double firstAccuracy, double secondAccuracy) {
    return dt>=6 && dt<=32 && distance>=0 && distance+firstAccuracy+secondAccuracy<1000;
}
static inline int verifiedArea(int first, int second, _Bool recent) {
    return recent && (first==1 || first==2) && first==second ? first : 0;
}
