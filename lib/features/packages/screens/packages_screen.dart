import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:url_launcher/url_launcher.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import '../../../core/providers/packages_provider.dart';
import '../../../core/models/package_model.dart';
import '../../../core/models/bundle_model.dart';
import '../../../shared/theme/app_theme.dart';
import '../../../shared/widgets/flag_view.dart';
import '../../../core/api/api_client.dart';
import '../../../core/config/app_config.dart';
import '../../../core/analytics/pixel.dart';
import '../widgets/plan_view.dart';

// ── Supplier colors ───────────────────────────────────────────────────────────
Color _supplierColor(String supplier) {
  switch (supplier) {
    case 'ir': return const Color(0xFF7C3AED); // iRoamly = ungu
    case 'ec': return const Color(0xFF16A34A); // eSIMCard = hijau
    default:   return const Color(0xFF0EA5E9);
  }
}

// ── Flag emoji from ISO-2 country code ───────────────────────────────────────
String _flagEmoji(String code) {
  if (code.length != 2) return '';
  const base = 0x1F1E6 - 65; // 'A' = 65
  return String.fromCharCode(base + code.codeUnitAt(0)) +
         String.fromCharCode(base + code.codeUnitAt(1));
}

// ── Country name ID from ISO-2 code ──────────────────────────────────────────
const _countryNames = <String, String>{
  'AF': 'Afghanistan', 'AL': 'Albania', 'DZ': 'Aljazair', 'AD': 'Andorra',
  'AO': 'Angola', 'AR': 'Argentina', 'AM': 'Armenia', 'AU': 'Australia',
  'AT': 'Austria', 'AZ': 'Azerbaijan', 'BH': 'Bahrain', 'BD': 'Bangladesh',
  'BY': 'Belarus', 'BE': 'Belgia', 'BZ': 'Belize', 'BJ': 'Benin',
  'BT': 'Bhutan', 'BO': 'Bolivia', 'BA': 'Bosnia', 'BW': 'Botswana',
  'BR': 'Brasil', 'BN': 'Brunei', 'BG': 'Bulgaria', 'KH': 'Kamboja',
  'CM': 'Kamerun', 'CA': 'Kanada', 'CL': 'Chili', 'CN': 'China',
  'CO': 'Kolombia', 'CG': 'Kongo', 'CR': 'Kosta Rika', 'HR': 'Kroasia',
  'CY': 'Siprus', 'CZ': 'Ceko', 'DK': 'Denmark', 'EC': 'Ekuador',
  'EG': 'Mesir', 'SV': 'El Salvador', 'EE': 'Estonia', 'ET': 'Etiopia',
  'FI': 'Finlandia', 'FR': 'Prancis', 'GE': 'Georgia', 'DE': 'Jerman',
  'GH': 'Ghana', 'GR': 'Yunani', 'GT': 'Guatemala', 'GN': 'Guinea',
  'HN': 'Honduras', 'HK': 'Hong Kong', 'HU': 'Hungaria', 'IS': 'Islandia',
  'IN': 'India', 'ID': 'Indonesia', 'IR': 'Iran', 'IQ': 'Irak',
  'IE': 'Irlandia', 'IL': 'Israel', 'IT': 'Italia', 'JM': 'Jamaika',
  'JP': 'Jepang', 'JO': 'Yordania', 'KZ': 'Kazakhstan', 'KE': 'Kenya',
  'KW': 'Kuwait', 'KG': 'Kirgizstan', 'KR': 'Korea Selatan', 'LA': 'Laos',
  'LV': 'Latvia', 'LB': 'Lebanon', 'LY': 'Libya', 'LI': 'Liechtenstein',
  'LT': 'Lithuania', 'LU': 'Luksemburg', 'MO': 'Makau', 'MK': 'Makedonia',
  'MG': 'Madagaskar', 'MY': 'Malaysia', 'MV': 'Maladewa', 'MT': 'Malta',
  'MR': 'Mauritania', 'MX': 'Meksiko', 'MD': 'Moldova', 'MC': 'Monako',
  'MN': 'Mongolia', 'ME': 'Montenegro', 'MA': 'Maroko', 'MZ': 'Mozambik',
  'MM': 'Myanmar', 'NP': 'Nepal', 'NL': 'Belanda', 'NZ': 'Selandia Baru',
  'NI': 'Nikaragua', 'NG': 'Nigeria', 'NO': 'Norwegia', 'OM': 'Oman',
  'PK': 'Pakistan', 'PA': 'Panama', 'PG': 'Papua', 'PY': 'Paraguay',
  'PE': 'Peru', 'PH': 'Filipina', 'PL': 'Polandia', 'PT': 'Portugal',
  'PR': 'Puerto Riko', 'QA': 'Qatar', 'RO': 'Rumania', 'RU': 'Rusia',
  'RW': 'Rwanda', 'SA': 'Arab Saudi', 'SN': 'Senegal', 'RS': 'Serbia',
  'SL': 'Sierra Leone', 'SG': 'Singapura', 'SK': 'Slovakia', 'SI': 'Slovenia',
  'SO': 'Somalia', 'ZA': 'Afrika Selatan', 'ES': 'Spanyol', 'LK': 'Sri Lanka',
  'SD': 'Sudan', 'SE': 'Swedia', 'CH': 'Swiss', 'SY': 'Suriah', 'TW': 'Taiwan',
  'TJ': 'Tajikistan', 'TZ': 'Tanzania', 'TH': 'Thailand', 'TL': 'Timor Leste',
  'TG': 'Togo', 'TN': 'Tunisia', 'TR': 'Turki', 'TM': 'Turkmenistan',
  'UG': 'Uganda', 'UA': 'Ukraina', 'AE': 'Uni Emirat', 'GB': 'Inggris',
  'US': 'Amerika', 'UY': 'Uruguay', 'UZ': 'Uzbekistan', 'VE': 'Venezuela',
  'VN': 'Vietnam', 'YE': 'Yaman', 'ZM': 'Zambia', 'ZW': 'Zimbabwe',
};

String _countryName(String code) => _countryNames[code.toUpperCase()] ?? code;

// ── Screen ────────────────────────────────────────────────────────────────────

class PackagesScreen extends StatefulWidget {
  final String countryCode;
  final String countryName;
  final String? countryFlag;
  // Topup mode: jika true, tampilkan hanya paket yang bisa topup dan tombol checkout = topup
  final bool topupMode;
  final String? topupOrderRef;
  final String? topupSupplier;

  const PackagesScreen({
    super.key,
    required this.countryCode,
    required this.countryName,
    this.countryFlag,
    this.topupMode = false,
    this.topupOrderRef,
    this.topupSupplier,
  });

  @override
  State<PackagesScreen> createState() => _PackagesScreenState();
}

class _PackagesScreenState extends State<PackagesScreen> {
  String _coverage  = 'single';   // 'single' | 'regional'
  String _typeFilter = 'all';      // 'all' | 'fixed' | 'unlimited'

  final _idr = NumberFormat.currency(locale: 'id_ID', symbol: 'Rp ', decimalDigits: 0);

  // Urutan tampilan group GB
  List<double> get _gbOrder => (AppConfig.gb.toList()..sort()).map((e) => e.toDouble()).toList();

  @override
  void initState() {
    super.initState();
    phTrack('lihat_paket', params: {'negara': widget.countryName});
    WidgetsBinding.instance.addPostFrameCallback((_) {
      context.read<PackagesProvider>().fetchPackages(widget.countryCode);
    });
  }

  /// Filter + urutkan paket
  List<EsimPackage> _filtered(List<EsimPackage> pkgs) {
    var list = pkgs.where((p) => p.isVisible).toList();
    // Di topup mode: info topup + kode paket ada di variants[] (can_topup, supplier, code),
    // sama seperti checkout. Ambil varian yang bisa topup & supplier-nya sama dengan eSIM lama,
    // lalu pakai kode + harga varian itu.
    if (widget.topupMode) {
      final sup = widget.topupSupplier;
      final result = <EsimPackage>[];
      for (final p in list) {
        if (p.variants.isNotEmpty) {
          final cands = p.variants
              .where((v) => v.canTopup && (sup == null || v.supplier == sup))
              .toList();
          if (cands.isEmpty) continue;
          final v = cands.firstWhere(
            (c) => c.isDefault,
            orElse: () => (cands..sort((a, b) => a.priceIdr.compareTo(b.priceIdr))).first,
          );
          result.add(p.withVariant(v));
        } else if (p.topup && p.packageCode.isNotEmpty && (sup == null || p.supplier == sup)) {
          result.add(p);
        }
      }
      list = result;
    }
    if (_typeFilter == 'fixed')     list = list.where((p) => !p.unlimited).toList();
    if (_typeFilter == 'unlimited') list = list.where((p) => p.unlimited).toList();
    return list;
  }

  /// Kelompokkan per kuota GB, urutan sesuai _gbOrder lalu Unlimited
  Map<String, List<EsimPackage>> _group(List<EsimPackage> pkgs) {
    final result = <String, List<EsimPackage>>{};
    for (final gb in _gbOrder) {
      final items = pkgs
          .where((p) => !p.unlimited && p.dataGb == gb)
          .toList()
        ..sort((a, b) => a.durationDays.compareTo(b.durationDays));
      if (items.isNotEmpty) result['${gb.toInt()} GB'] = items;
    }
    final unl = pkgs.where((p) => p.unlimited).toList()
      ..sort((a, b) => a.durationDays.compareTo(b.durationDays));
    if (unl.isNotEmpty) result['Unlimited'] = unl;
    return result;
  }

  int _count(String t, List<EsimPackage> all) {
    final list = all.where((p) => p.isVisible).toList();
    if (t == 'fixed')     return list.where((p) => !p.unlimited).length;
    if (t == 'unlimited') return list.where((p) => p.unlimited).length;
    return list.length;
  }

  // Web: kembali ke halaman pertama di gohosim.com. Aplikasi: pilih negara.
  void _openHomepage() {
    if (kIsWeb) {
      launchUrl(Uri.parse('https://gohosim.com/'), webOnlyWindowName: '_self');
    } else {
      context.go('/packages');
    }
  }

  @override
  Widget build(BuildContext context) {
    final provider    = context.watch<PackagesProvider>();
    final singlePkgs  = provider.packages;
    final bundles     = provider.bundles;

    final isLoading = _coverage == 'regional' ? provider.loadingBundles : provider.loading;
    final hasError  = _coverage == 'regional' ? provider.bundlesError != null : provider.error != null;
    final errorMsg  = _coverage == 'regional' ? (provider.bundlesError ?? '') : (provider.error ?? '');

    // For single coverage
    final filtered = _coverage == 'single' ? _filtered(singlePkgs) : <EsimPackage>[];
    final grouped  = _coverage == 'single' ? _group(filtered) : <String, List<EsimPackage>>{};

    // Paket count badge for header (single coverage only)
    final headerBadgeText = _coverage == 'single' && !isLoading && !hasError
        ? '${filtered.length} paket'
        : _coverage == 'regional' && !isLoading && !hasError
            ? '${bundles.length} area'
            : null;

    // Pembelian biasa memakai tampilan pilih-paket; mode topup tetap daftar.
    if (!widget.topupMode) {
      return PlanView(
        countryCode: widget.countryCode,
        countryName: widget.countryName,
        flag: widget.countryFlag ?? _flagEmoji(widget.countryCode.toUpperCase()),
        packages: singlePkgs.where((p) => p.isVisible).toList(),
        loading: provider.loading,
        error: provider.error,
        bundleCount: bundles.length,
        bundles: _BundleListView(
          bundles: bundles,
          idr: _idr,
          countryName: widget.countryName,
        ),
        price: (v) => _idr.format(v),
        onBuy: (p, options) => context.push('/checkout', extra: {
          'package': p,
          'options': options,
          'countryName': widget.countryName,
        }),
        onDetail: (p) => context.push('/package-detail',
            extra: {'package': p, 'countryName': widget.countryName}),
        onRetry: () => provider.fetchPackages(widget.countryCode),
        onHome: _openHomepage,
        onAllCountries: _openHomepage,
      );
    }

    return Scaffold(
      backgroundColor: AppTheme.bgLight,
      appBar: AppBar(
        backgroundColor: AppTheme.primary,
        foregroundColor: Colors.white,
        elevation: 0,
        title: Text(widget.countryName,
            style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
        leading: IconButton(
          icon: const Icon(Icons.arrow_back, color: Colors.white),
          onPressed: () => context.pop(),
        ),
      ),
      body: Column(
        children: [

          // ── Header teal ──────────────────────────────────────────
          Container(
            color: AppTheme.primary,
            padding: const EdgeInsets.fromLTRB(16, 6, 16, 16),
            child: Column(
              children: [
                // Flag + nama + jumlah
                Row(children: [
                  if ((widget.countryFlag ?? '').isNotEmpty) ...[
                    FlagView(widget.countryFlag!, size: 22),
                    const SizedBox(width: 8),
                  ],
                  Expanded(
                    child: Text(widget.countryName,
                        style: const TextStyle(color: Colors.white, fontSize: 16,
                            fontWeight: FontWeight.bold)),
                  ),
                  if (headerBadgeText != null)
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                      decoration: BoxDecoration(
                        color: Colors.white.withOpacity(0.2),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Text(headerBadgeText,
                          style: const TextStyle(color: Colors.white, fontSize: 11,
                              fontWeight: FontWeight.w600)),
                    ),
                ]),
                const SizedBox(height: 12),

                // Coverage tab (sembunyikan di topup mode — hanya Negara Ini)
                if (!widget.topupMode)
                  _CompactTab(options: [
                    _TabOpt(
                      label: 'Negara Ini',
                      count: provider.loading ? null : _count('all', singlePkgs),
                      active: _coverage == 'single',
                      onTap: () => setState(() { _coverage = 'single'; _typeFilter = 'all'; }),
                    ),
                    _TabOpt(
                      label: 'Multi Negara',
                      count: provider.loadingBundles ? null : bundles.length,
                      active: _coverage == 'regional',
                      onTap: () => setState(() { _coverage = 'regional'; _typeFilter = 'all'; }),
                    ),
                  ]),

                // Type filter (hanya untuk single)
                if (_coverage == 'single') ...[
                  const SizedBox(height: 8),
                  Row(children: [
                    _TypeChip(label: 'Semua',    active: _typeFilter == 'all',
                        onTap: () => setState(() => _typeFilter = 'all')),
                    const SizedBox(width: 6),
                    _TypeChip(label: 'Fixed',
                        count: provider.loading ? null : _count('fixed', singlePkgs),
                        active: _typeFilter == 'fixed',
                        onTap: () => setState(() => _typeFilter = 'fixed')),
                    const SizedBox(width: 6),
                    _TypeChip(label: 'Unlimited',
                        count: provider.loading ? null : _count('unlimited', singlePkgs),
                        active: _typeFilter == 'unlimited',
                        onTap: () => setState(() => _typeFilter = 'unlimited')),
                  ]),
                ],
              ],
            ),
          ),

          // ── Banner topup mode ────────────────────────────────────
          if (widget.topupMode)
            Container(
              width: double.infinity,
              margin: const EdgeInsets.fromLTRB(14, 10, 14, 0),
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: const Color(0xFF059669).withOpacity(0.1),
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: const Color(0xFF059669).withOpacity(0.4)),
              ),
              child: Row(
                children: const [
                  Icon(Icons.info_outline, size: 16, color: Color(0xFF059669)),
                  SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'Mode Topup — pilih paket untuk menambah data ke eSIM aktif. Tidak perlu scan QR code baru.',
                      style: TextStyle(fontSize: 12, color: Color(0xFF059669)),
                    ),
                  ),
                ],
              ),
            ),

          // ── List ─────────────────────────────────────────────────
          Expanded(
            child: isLoading
                ? const Center(child: CircularProgressIndicator(color: AppTheme.primary))
                : hasError
                    ? _ErrorState(message: errorMsg,
                        onRetry: () => provider.fetchPackages(widget.countryCode))
                    : _coverage == 'regional'
                        ? bundles.isEmpty
                            ? const _EmptyState()
                            : _BundleListView(
                                bundles: bundles,
                                idr: _idr,
                                countryName: widget.countryName,
                              )
                        : filtered.isEmpty
                            ? const _EmptyState()
                            : ListView.builder(
                                padding: const EdgeInsets.fromLTRB(14, 14, 14, 28),
                                itemCount: grouped.length,
                                itemBuilder: (_, i) {
                                  final label  = grouped.keys.elementAt(i);
                                  final items  = grouped[label]!;
                                  final isUnl  = label == 'Unlimited';
                                  return _GroupSection(
                                    label: label,
                                    isUnlimited: isUnl,
                                    items: items,
                                    idr: _idr,
                                    countryName: widget.countryName,
                                    topupMode: widget.topupMode,
                                    topupOrderRef: widget.topupOrderRef,
                                  );
                                },
                              ),
          ),
        ],
      ),
    );
  }
}

// ── Bundle list view ──────────────────────────────────────────────────────────

class _BundleListView extends StatelessWidget {
  final List<Bundle> bundles;
  final NumberFormat idr;
  final String countryName;

  const _BundleListView({
    required this.bundles,
    required this.idr,
    required this.countryName,
  });

  static const _gbOrder = [1.0, 2.0, 3.0, 5.0, 10.0, 20.0, 30.0];

  Map<String, List<EsimPackage>> _groupBundlePkgs(List<EsimPackage> pkgs) {
    final result = <String, List<EsimPackage>>{};
    for (final gb in _gbOrder) {
      final items = pkgs
          .where((p) => !p.unlimited && p.dataGb == gb)
          .toList()
        ..sort((a, b) => a.durationDays.compareTo(b.durationDays));
      if (items.isNotEmpty) result['${gb % 1 == 0 ? gb.toInt() : gb} GB'] = items;
    }
    final unl = pkgs.where((p) => p.unlimited).toList()
      ..sort((a, b) => a.durationDays.compareTo(b.durationDays));
    if (unl.isNotEmpty) result['Unlimited'] = unl;
    return result;
  }

  @override
  Widget build(BuildContext context) {
    final sections = <Widget>[];

    for (final bundle in bundles) {
      final codes = bundle.countryCodes;
      final names = codes.map(_countryName).toList();

      // Judul bundle: "JEPANG & KOREA SELATAN"
      final titleText = names.map((n) => n.toUpperCase()).join(' & ');

      // Header banner
      sections.add(
        Container(
          margin: const EdgeInsets.fromLTRB(0, 16, 0, 10),
          width: double.infinity,
          padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 16),
          decoration: BoxDecoration(
            color: AppTheme.primary,
            borderRadius: BorderRadius.circular(12),
            boxShadow: [
              BoxShadow(
                color: AppTheme.primary.withOpacity(0.35),
                blurRadius: 8,
                offset: const Offset(0, 3),
              ),
            ],
          ),
          child: Column(
            children: [
              Text(
                titleText,
                textAlign: TextAlign.center,
                style: const TextStyle(
                  color: Colors.white,
                  fontWeight: FontWeight.bold,
                  fontSize: 14,
                  letterSpacing: 0.5,
                ),
              ),
              const SizedBox(height: 8),
              // Flag + nama tiap negara (wrap supaya tidak overflow)
              Wrap(
                alignment: WrapAlignment.center,
                spacing: 8,
                runSpacing: 4,
                children: codes.asMap().entries.map((e) {
                  final i = e.key;
                  final code = e.value;
                  return Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (i > 0)
                        const Padding(
                          padding: EdgeInsets.only(right: 8),
                          child: Text('·', style: TextStyle(color: Colors.white54)),
                        ),
                      FlagView(_flagEmoji(code), size: 16),
                      const SizedBox(width: 4),
                      Text(
                        _countryName(code),
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  );
                }).toList(),
              ),
            ],
          ),
        ),
      );

      // Grouped packages (same style as Negara Ini)
      final grouped = _groupBundlePkgs(bundle.packages);
      for (final entry in grouped.entries) {
        final label = entry.key;
        final items = entry.value;
        final isUnl = label == 'Unlimited';
        sections.add(_GroupSection(
          label: label,
          isUnlimited: isUnl,
          items: items,
          idr: idr,
          countryName: countryName,
        ));
      }
    }

    return ListView(
      padding: const EdgeInsets.fromLTRB(14, 4, 14, 28),
      children: sections,
    );
  }
}

// ── Group section (badge GB + list row per durasi) ────────────────────────────

class _GroupSection extends StatelessWidget {
  final String label;
  final bool isUnlimited;
  final List<EsimPackage> items;
  final NumberFormat idr;
  final String countryName;
  final bool topupMode;
  final String? topupOrderRef;

  const _GroupSection({
    required this.label,
    required this.isUnlimited,
    required this.items,
    required this.idr,
    required this.countryName,
    this.topupMode = false,
    this.topupOrderRef,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(bottom: 8, top: 4),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 7),
            decoration: BoxDecoration(
              color: isUnlimited ? AppTheme.cta : AppTheme.primary,
              borderRadius: BorderRadius.circular(20),
              boxShadow: [
                BoxShadow(
                  color: (isUnlimited ? AppTheme.cta : AppTheme.primary).withOpacity(0.35),
                  blurRadius: 8,
                  offset: const Offset(0, 3),
                ),
              ],
            ),
            child: Text(
              label,
              style: const TextStyle(
                color: Colors.white,
                fontWeight: FontWeight.bold,
                fontSize: 15,
                letterSpacing: 0.3,
              ),
            ),
          ),
        ),
        Container(
          margin: const EdgeInsets.only(bottom: 16),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(12),
            border: Border(
              left: BorderSide(
                color: isUnlimited ? AppTheme.cta : AppTheme.primary,
                width: 3,
              ),
            ),
            boxShadow: [
              BoxShadow(color: Colors.black.withOpacity(0.08), blurRadius: 8, offset: const Offset(0, 2)),
            ],
          ),
          width: double.infinity,
          child: LayoutBuilder(builder: (context, box) {
            // Layar lebar: dua paket per baris.
            final columns = box.maxWidth > 600 ? 2 : 1;
            final width = (box.maxWidth / columns).floorToDouble();
            final lastRowStart = ((items.length - 1) ~/ columns) * columns;
            return Wrap(
              children: items.asMap().entries.map((e) {
                return SizedBox(
                  width: width,
                  child: _DurationRow(
                    pkg: e.value,
                    idr: idr,
                    isLast: e.key >= lastRowStart,
                    countryName: countryName,
                    topupMode: topupMode,
                    topupOrderRef: topupOrderRef,
                  ),
                );
              }).toList(),
            );
          }),
        ),
      ],
    );
  }
}

// ── Row per durasi dalam satu group ──────────────────────────────────────────

class _DurationRow extends StatelessWidget {
  final EsimPackage pkg;
  final NumberFormat idr;
  final bool isLast;
  final String countryName;
  final bool topupMode;
  final String? topupOrderRef;

  const _DurationRow({
    required this.pkg,
    required this.idr,
    required this.isLast,
    required this.countryName,
    this.topupMode = false,
    this.topupOrderRef,
  });

  Future<void> _doTopup(BuildContext context) async {
    if (topupOrderRef == null) return;
    final messenger = ScaffoldMessenger.of(context);
    if (pkg.packageCode.isEmpty) {
      messenger.showSnackBar(
        const SnackBar(content: Text('Kode paket tidak ditemukan'), backgroundColor: Colors.red),
      );
      return;
    }
    // Loading dialog
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (_) => const AlertDialog(
        content: Row(
          children: [
            CircularProgressIndicator(),
            SizedBox(width: 16),
            Text('Memproses topup...'),
          ],
        ),
      ),
    );
    try {
      final res = await ApiClient.post(
        '/esim/$topupOrderRef/topup',
        {'package_code': pkg.packageCode},
        auth: true,
      );
      if (context.mounted) Navigator.of(context).pop(); // tutup loading
      final ok = res['ok'] == true;
      if (!ok) {
        final errMsg = res['error']?.toString() ?? 'Topup gagal';
        if (context.mounted) {
          messenger.showSnackBar(
            SnackBar(content: Text(errMsg), backgroundColor: Colors.red),
          );
        }
        return;
      }
      if (context.mounted) {
        showDialog(
          context: context,
          builder: (_) => AlertDialog(
            title: const Text('Topup Berhasil'),
            content: Text(
              'Topup data ${pkg.durationLabel} berhasil diproses.\n'
              'Data akan aktif dalam beberapa saat.',
            ),
            actions: [
              TextButton(
                onPressed: () {
                  Navigator.of(context).pop();
                  context.pop(); // kembali ke halaman eSIM
                },
                child: const Text('OK'),
              ),
            ],
          ),
        );
      }
    } catch (e) {
      if (context.mounted) Navigator.of(context).pop(); // tutup loading
      if (context.mounted) {
        messenger.showSnackBar(
          SnackBar(
            content: Text('Topup gagal: ${e.toString()}'),
            backgroundColor: Colors.red,
          ),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final supplierColor = _supplierColor(pkg.supplier);

    return InkWell(
      onTap: () => context.push('/package-detail', extra: {
        'package': pkg,
        'countryName': countryName,
      }),
      borderRadius: BorderRadius.only(
        bottomLeft:  isLast ? const Radius.circular(12) : Radius.zero,
        bottomRight: isLast ? const Radius.circular(12) : Radius.zero,
      ),
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        pkg.durationLabel,
                        style: const TextStyle(
                          fontSize: 17,
                          fontWeight: FontWeight.bold,
                          color: AppTheme.textDark,
                        ),
                      ),
                      const SizedBox(height: 6),
                      Wrap(
                        spacing: 5,
                        runSpacing: 4,
                        children: [
                          _SmallTag(
                            icon: Icons.signal_cellular_alt,
                            label: pkg.speed,
                            color: supplierColor,
                          ),
                          if (pkg.hotspot)
                            const _SmallTag(
                              icon: Icons.wifi_tethering,
                              label: 'Hotspot',
                              color: Color(0xFF0891B2),
                            ),
                          if (pkg.unlimited && pkg.dailyQuotaGb > 0)
                            _SmallTag(
                              icon: Icons.all_inclusive,
                              label: '${pkg.dailyQuotaGb % 1 == 0 ? pkg.dailyQuotaGb.toInt() : pkg.dailyQuotaGb}GB/hari',
                              color: AppTheme.cta,
                            ),
                          if (pkg.unlimited && pkg.dailyQuotaGb <= 0)
                            _SmallTag(
                              icon: Icons.all_inclusive,
                              label: 'Unlimited',
                              color: AppTheme.cta,
                            ),
                          if (pkg.isRegional)
                            _SmallTag(
                              icon: Icons.public_outlined,
                              label: '${pkg.supportedCountries.length} negara',
                              color: const Color(0xFF7C3AED),
                            ),
                          if (kTopupEnabled && pkg.topup)
                            const _SmallTag(
                              icon: Icons.refresh,
                              label: 'Top Up',
                              color: Color(0xFF059669),
                            ),
                        ],
                      ),
                    ],
                  ),
                ),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Text(
                      idr.format(pkg.priceIdr),
                      style: const TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.bold,
                        color: AppTheme.primary,
                      ),
                    ),
                    const SizedBox(height: 6),
                    SizedBox(
                      height: 32,
                      child: ElevatedButton(
                        onPressed: topupMode
                            ? () => _doTopup(context)
                            : () => context.push('/checkout', extra: {
                                  'package': pkg,
                                  'countryName': countryName,
                                }),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: topupMode ? const Color(0xFF059669) : AppTheme.cta,
                          foregroundColor: Colors.white,
                          padding: const EdgeInsets.symmetric(horizontal: 14),
                          minimumSize: Size.zero,
                          shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(16)),
                          elevation: 0,
                        ),
                        child: Text(
                          topupMode ? 'Topup' : 'Beli',
                          style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold),
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          if (!isLast)
            const Divider(height: 1, indent: 14, endIndent: 14, color: Color(0xFFF0EDE0)),
        ],
      ),
    );
  }
}

// ── Small tag ─────────────────────────────────────────────────────────────────

class _SmallTag extends StatelessWidget {
  final IconData icon;
  final String label;
  final Color color;
  const _SmallTag({required this.icon, required this.label, required this.color});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
      decoration: BoxDecoration(
        color: color.withOpacity(0.1),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: color.withOpacity(0.3)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 11, color: color),
          const SizedBox(width: 3),
          Text(label,
              style: TextStyle(fontSize: 11, color: color, fontWeight: FontWeight.w700)),
        ],
      ),
    );
  }
}

// ── Compact coverage tab ──────────────────────────────────────────────────────

class _TabOpt {
  final String label;
  final int? count;
  final bool active;
  final VoidCallback onTap;
  const _TabOpt({required this.label, this.count, required this.active, required this.onTap});
}

class _CompactTab extends StatelessWidget {
  final List<_TabOpt> options;
  const _CompactTab({required this.options});

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 36,
      decoration: BoxDecoration(
        color: Colors.white.withOpacity(0.18),
        borderRadius: BorderRadius.circular(18),
      ),
      child: Row(
        children: options.asMap().entries.map((e) {
          final i = e.key;
          final opt = e.value;
          return Expanded(
            child: GestureDetector(
              onTap: opt.onTap,
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 150),
                height: 36,
                decoration: BoxDecoration(
                  color: opt.active ? Colors.white : Colors.transparent,
                  borderRadius: BorderRadius.horizontal(
                    left:  i == 0 ? const Radius.circular(18) : Radius.zero,
                    right: i == options.length - 1 ? const Radius.circular(18) : Radius.zero,
                  ),
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Text(opt.label,
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                          color: opt.active ? AppTheme.primary : Colors.white,
                        )),
                    if (opt.count != null) ...[
                      const SizedBox(width: 4),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
                        decoration: BoxDecoration(
                          color: opt.active
                              ? AppTheme.primary.withOpacity(0.12)
                              : Colors.white.withOpacity(0.3),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Text('${opt.count}',
                            style: TextStyle(
                              fontSize: 10,
                              fontWeight: FontWeight.bold,
                              color: opt.active ? AppTheme.primary : Colors.white,
                            )),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          );
        }).toList(),
      ),
    );
  }
}

// ── Type chip ─────────────────────────────────────────────────────────────────

class _TypeChip extends StatelessWidget {
  final String label;
  final int? count;
  final bool active;
  final VoidCallback onTap;
  const _TypeChip({required this.label, this.count, required this.active, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 150),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        decoration: BoxDecoration(
          color: active ? Colors.white : Colors.transparent,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
            color: active ? Colors.white : Colors.white.withOpacity(0.5),
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(label,
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  color: active ? AppTheme.primary : Colors.white,
                )),
            if (count != null) ...[
              const SizedBox(width: 4),
              Text('($count)',
                  style: TextStyle(
                    fontSize: 11,
                    color: active ? AppTheme.primary.withOpacity(0.7) : Colors.white70,
                    fontWeight: FontWeight.w600,
                  )),
            ],
          ],
        ),
      ),
    );
  }
}

// ── Empty / Error ─────────────────────────────────────────────────────────────

class _EmptyState extends StatelessWidget {
  const _EmptyState();
  @override
  Widget build(BuildContext context) {
    return const Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(Icons.search_off_outlined, size: 44, color: AppTheme.textGrey),
          SizedBox(height: 10),
          Text('Tidak ada paket tersedia',
              style: TextStyle(color: AppTheme.textGrey, fontSize: 13,
                  fontWeight: FontWeight.w600)),
        ],
      ),
    );
  }
}

class _ErrorState extends StatelessWidget {
  final String message;
  final VoidCallback onRetry;
  const _ErrorState({required this.message, required this.onRetry});

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          const Icon(Icons.error_outline, size: 44, color: AppTheme.danger),
          const SizedBox(height: 10),
          Text(message,
              style: const TextStyle(color: AppTheme.textGrey, fontSize: 13,
                  fontWeight: FontWeight.w600)),
          const SizedBox(height: 14),
          ElevatedButton(onPressed: onRetry, child: const Text('Coba lagi')),
        ],
      ),
    );
  }
}
