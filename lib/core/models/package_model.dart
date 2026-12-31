import '../config/app_config.dart';
/// Penanda sumber anonim dari server (a/b/c) -> kode internal untuk warna badge.
String _supplierFromSrc(dynamic src) {
  switch (src) {
    case 'a': return 'ea';
    case 'b': return 'ir';
    case 'c': return 'ec';
    default:  return '';
  }
}

// ── Model untuk 1 pilihan varian (speed / operator / premium) ──
class PackageVariant {
  final String code;
  final String label;      // "4G", "4G/5G", "DOCOMO", "KDDI/Softbank", "Standard", "Premium ⭐ (IIJ)"
  final String? speed;
  final List<String> operators;
  final double priceUsd;
  final int priceIdr;
  final bool isDefault;
  final String supplier;
  final bool isPremium;
  final String? premiumTier;
  final String? premiumNote;
  final bool canTopup;

  const PackageVariant({
    required this.code,
    required this.label,
    this.speed,
    this.operators = const [],
    required this.priceUsd,
    required this.priceIdr,
    required this.isDefault,
    required this.supplier,
    this.isPremium = false,
    this.premiumTier,
    this.premiumNote,
    this.canTopup = false,
  });

  factory PackageVariant.fromJson(Map<String, dynamic> j) {
    return PackageVariant(
      code:        j['pid'] ?? j['code'] ?? '',
      label:       j['label'] ?? '',
      speed:       j['speed'] as String?,
      operators:   (j['operators'] as List?)?.map((e) => e.toString()).toList() ?? [],
      priceUsd:    ((j['price_usd'] ?? 0) as num).toDouble(),
      priceIdr:    ((j['price_idr'] ?? 0) as num).toInt(),
      isDefault:   j['is_default'] == true,
      supplier:    j['supplier'] ?? _supplierFromSrc(j['src']),
      isPremium:   j['is_premium'] == true,
      premiumTier: j['premium_tier'] as String?,
      premiumNote: j['premium_note'] as String?,
      canTopup:    j['can_topup'] == true,
    );
  }
}

class EsimPackage {
  final String packageCode;
  final String supplier;       // 'ea' | 'ir' | 'ec'
  final String name;
  final String locationCode;
  final String locationName;
  final double dataGb;         // 0 = unlimited
  final bool unlimited;
  final int durationDays;
  final double priceUsd;
  final int priceIdr;          // harga jual ke customer (IDR)
  final String speed;          // 4G / 5G
  final bool hotspot;
  final bool isPremium;        // badge ⭐
  final String premiumTier;    // "Non-HK IP", "MY IP", "IIJ" (kosong = standar)
  final double dailyQuotaGb;  // kuota per hari untuk unlimited (0 = full unlimited)
  final String coverageType;  // 'single' | 'regional'
  final List<String> supportedCountries; // ISO codes untuk regional bundles
  final bool isHidden;        // paket admin-only, tidak ditampilkan ke customer
  final String fup;           // Fair Use Policy info (opsional)
  final bool topup;           // bisa diisi ulang / top-up
  final List<String> operators; // jaringan/operator yg didukung
  final String activationType;  // e.g. "auto" / "manual"
  final int shelfDays;          // masa aktif sebelum dipakai (hari)
  final String description;     // deskripsi/remark paket dari supplier
  final String apn;             // APN setting (untuk eSIM Access)
  final String breakoutIp;      // asal IP / negara breakout (eSIM Access)
  final int throttleKbps;       // kecepatan setelah FUP (Kbps)

  // ── Varian paket (speed / operator / premium) ─────────────────
  // Kosong = tidak ada pilihan, langsung checkout
  final List<PackageVariant> variants;
  // 'speed' | 'operator' | 'premium' | null
  final String? variantType;

  EsimPackage({
    required this.packageCode,
    required this.supplier,
    required this.name,
    required this.locationCode,
    required this.locationName,
    required this.dataGb,
    required this.unlimited,
    required this.durationDays,
    required this.priceUsd,
    required this.priceIdr,
    required this.speed,
    required this.hotspot,
    required this.isPremium,
    this.premiumTier = '',
    this.dailyQuotaGb = 0,
    this.coverageType = 'single',
    this.supportedCountries = const [],
    this.isHidden = false,
    this.fup = '',
    this.topup = false,
    this.operators = const [],
    this.activationType = '',
    this.shelfDays = 0,
    this.description = '',
    this.apn = '',
    this.breakoutIp = '',
    this.throttleKbps = 0,
    this.variants = const [],
    this.variantType,
  });

  factory EsimPackage.fromJson(Map<String, dynamic> j) {
    final unlimited = j['unlimited'] == true || j['data_gb'] == null || (j['data_gb'] is num && (j['data_gb'] as num) == 0);

    // Parse supported_countries
    List<String> countries = [];
    final rawCountries = j['supported_countries'] ?? j['supportedCountries'];
    if (rawCountries is List) {
      countries = rawCountries.map((e) => e.toString()).toList();
    } else if (rawCountries is String && rawCountries.isNotEmpty) {
      countries = rawCountries.split(',').map((e) => e.trim()).toList();
    }

    // Detect coverage type: multi-country jika ada supported_countries > 1 atau location_code mengandung koma
    final locCode = (j['location_code'] ?? j['locationCode'] ?? j['country_code'] ?? '') as String;
    String coverageType = (j['coverage_type'] ?? j['coverageType'] ?? 'single') as String;
    if (coverageType == 'single' && (countries.length > 1 || locCode.contains(','))) {
      coverageType = 'regional';
    }

    // Parse variants[]
    final List<PackageVariant> variants = [];
    final rawVariants = j['variants'];
    if (rawVariants is List) {
      for (final v in rawVariants) {
        if (v is Map<String, dynamic>) {
          variants.add(PackageVariant.fromJson(v));
        }
      }
    }

    return EsimPackage(
      packageCode: j['pid'] ?? j['package_code'] ?? j['packageCode'] ?? j['code'] ?? j['slug'] ?? '',
      supplier: j['supplier'] ?? _supplierFromSrc(j['src']),
      name: j['name'] ?? '',
      locationCode: locCode,
      locationName: j['location_name'] ?? j['locationName'] ?? j['country_name'] ?? j['country'] ?? '',
      dataGb: unlimited ? 0 : ((j['data_gb'] ?? 0) as num).toDouble(),
      unlimited: unlimited,
      durationDays: (j['duration_days'] ?? j['duration'] ?? 0) as int,
      priceUsd: ((j['price_usd'] ?? j['price'] ?? 0) as num).toDouble(),
      priceIdr: (j['price_idr'] ?? 0) as int,
      speed: j['speed'] ?? '4G',
      hotspot: j['hotspot'] == true,
      isPremium: j['is_premium'] == true,
      premiumTier: (j['premium_tier'] ?? '').toString(),
      dailyQuotaGb: ((j['daily_quota_gb'] ?? j['dailyQuotaGb'] ?? 0) as num).toDouble(),
      coverageType: coverageType,
      supportedCountries: countries,
      isHidden: j['is_hidden'] == true || j['isHidden'] == true,
      fup: (j['fup'] ?? '') as String,
      topup: j['topup'] == true || j['can_renew'] == true,
      operators: (j['operators'] as List?)?.map((e) => e.toString()).toList() ?? [],
      activationType: (j['activation_type'] ?? j['activationType'] ?? '') as String,
      shelfDays: (j['shelf_days'] ?? j['shelfDays'] ?? j['validity_days'] ?? 0) as int,
      description: (j['description'] ?? '') as String,
      apn: (j['apn'] ?? '') as String,
      breakoutIp: (j['breakout_ip'] ?? j['breakoutIp'] ?? '') as String,
      throttleKbps: ((j['throttle_kbps'] ?? j['throttleKbps'] ?? 0) as num).toInt(),
      variants: variants,
      variantType: j['variant_type'] as String?,
    );
  }

  /// Buat copy EsimPackage dengan data dari varian yang dipilih
  EsimPackage withVariant(PackageVariant v) {
    return EsimPackage(
      packageCode:        v.code,
      supplier:           v.supplier,
      name:               name,
      locationCode:       locationCode,
      locationName:       locationName,
      dataGb:             dataGb,
      unlimited:          unlimited,
      durationDays:       durationDays,
      priceUsd:           v.priceUsd,
      priceIdr:           v.priceIdr,
      speed:              v.speed ?? speed,
      hotspot:            hotspot,
      isPremium:          v.isPremium,
      premiumTier:        premiumTier,
      dailyQuotaGb:       dailyQuotaGb,
      coverageType:       coverageType,
      supportedCountries: supportedCountries,
      isHidden:           isHidden,
      fup:                fup,
      topup:              topup,
      operators:          v.operators.isNotEmpty ? v.operators : operators,
      activationType:     activationType,
      shelfDays:          shelfDays,
      description:        description,
      apn:                apn,
      breakoutIp:         breakoutIp,
      throttleKbps:       throttleKbps,
      variants:           variants,
      variantType:        variantType,
    );
  }

  String get dataLabel => unlimited ? 'Unlimited' : '${dataGb % 1 == 0 ? dataGb.toInt() : dataGb} GB';
  String get durationLabel => '$durationDays Hari';
  bool get isRegional => coverageType == 'regional' || supportedCountries.length > 1;
  bool get hasVariants => variants.length > 1;

  /// Filter data GB yang diizinkan
  /// Ukuran data yang ditampilkan: diatur dari dashboard (AppConfig.gb)
  bool get isAllowedSize => unlimited || (dataGb >= 1 && AppConfig.gb.contains(dataGb.round()));

  /// Durasi yang ditampilkan: diatur dari dashboard (AppConfig.days)
  bool get isAllowedDuration => AppConfig.days.contains(durationDays);

  /// Lolos semua filter tampilan
  bool get isVisible => isAllowedSize && isAllowedDuration && !isHidden;
}
