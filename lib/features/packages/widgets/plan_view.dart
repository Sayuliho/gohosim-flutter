import 'package:flutter/material.dart';

import '../../../core/models/package_model.dart';
import '../../../shared/theme/app_theme.dart';
import '../../../shared/widgets/flag_view.dart';

const _bg = Color(0xFFF5F9F9);
const _line = Color(0xFFE1EAEC);
const _ink = Color(0xFF102D40);
const _sea = Color(0xFF007876);
const _muted = Color(0xFF58717B);

// Warna badge jaringan = penanda supplier (tanpa menyebut namanya).
Color _supplierColor(String supplier) {
  switch (supplier) {
    case 'ir':
      return const Color(0xFF7C3AED); // ungu
    case 'ec':
      return const Color(0xFF16A34A); // hijau
    default:
      return const Color(0xFF0284C7); // biru
  }
}

Widget _badge(String text, String supplier) {
  final color = _supplierColor(supplier);
  return Container(
    padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
    decoration: BoxDecoration(
      color: color.withOpacity(0.12),
      borderRadius: BorderRadius.circular(6),
      border: Border.all(color: color.withOpacity(0.45)),
    ),
    child: Text(text,
        style:
            TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: color)),
  );
}

/// Halaman paket per negara: pilih jenis dan masa aktif, lalu bandingkan semua
/// kuota beserta harganya dalam satu daftar.
/// Layar lebar: pilihan di kiri, ringkasan di kanan. HP: satu kolom,
/// harga dan tombol beli menempel di bawah.
class PlanView extends StatefulWidget {
  final String countryCode;
  final String countryName;
  final String flag;
  final List<EsimPackage> packages;
  final bool loading;
  final String? error;
  final int bundleCount;
  final Widget bundles;
  final String Function(int) price;
  final void Function(EsimPackage) onBuy;
  final void Function(EsimPackage) onDetail;
  final VoidCallback onRetry;
  final VoidCallback onHome;
  final VoidCallback onAllCountries;

  const PlanView({
    super.key,
    required this.countryCode,
    required this.countryName,
    required this.flag,
    required this.packages,
    required this.loading,
    required this.error,
    required this.bundleCount,
    required this.bundles,
    required this.price,
    required this.onBuy,
    required this.onDetail,
    required this.onRetry,
    required this.onHome,
    required this.onAllCountries,
  });

  @override
  State<PlanView> createState() => _PlanViewState();
}

class _PlanViewState extends State<PlanView> {
  bool _regional = false;
  bool _unlimited = false;
  double _size = -1;
  int _days = -1;
  EsimPackage? _sel; // pilihan pembeli
  double? _open; // kuota yang pilihannya sedang dibuka

  double _sizeOf(EsimPackage p) => p.unlimited ? p.dailyQuotaGb : p.dataGb;

  String _num(double v) => v % 1 == 0 ? '${v.toInt()}' : '$v';

  String _sizeLabel(bool unlimited, double v) {
    if (!unlimited) return '${_num(v)} GB';
    return v > 0 ? '${_num(v)} GB/hari' : 'Tanpa batas';
  }

  // Nama operator untuk jendela detail: dirapikan dan tanpa kode supplier.
  String _operators(EsimPackage p) {
    const hidden = {'', 'EC', 'EA', 'IR', 'ESIMCARD', 'ESIM ACCESS', 'IROAMLY'};
    var names = p.operators;
    // Paket bervarian menyimpan operatornya di varian yang harganya sama.
    if (names.isEmpty) {
      for (final v in p.variants) {
        if (v.priceIdr == p.priceIdr) {
          names = v.operators;
          break;
        }
      }
    }
    final result = <String, String>{};
    for (final part in names.expand((n) => n.split('/'))) {
      var name = part.trim();
      if (hidden.contains(name.toUpperCase())) continue;
      if (name.toLowerCase() == 'au') name = 'KDDI';
      if (name.toUpperCase() == 'SOFTBANK') name = 'SoftBank';
      result.putIfAbsent(name.toUpperCase(), () => name);
    }
    return result.values.join(', ');
  }

  /// Satu kelompok per kuota. Isinya paket dengan masa aktif yang dipilih,
  /// ditambah paket yang lebih lama kalau kuota itu tidak ada di hari tersebut
  /// atau harganya sama/lebih murah. Tiap kelompok diurutkan dari termurah.
  List<List<EsimPackage>> _groups(List<EsimPackage> pool, int days) {
    int byPrice(EsimPackage a, EsimPackage b) {
      final price = a.priceIdr.compareTo(b.priceIdr);
      return price != 0 ? price : a.durationDays.compareTo(b.durationDays);
    }

    // "Tanpa batas" (0) diletakkan paling bawah.
    double rank(double v) => v > 0 ? v : double.infinity;
    final sizes = pool.map(_sizeOf).toSet().toList()
      ..sort((a, b) => rank(a).compareTo(rank(b)));

    final result = <List<EsimPackage>>[];
    for (final size in sizes) {
      final same = pool.where((p) => _sizeOf(p) == size).toList();
      final exact = same.where((p) => p.durationDays == days).toList()
        ..sort(byPrice);
      final longer = same.where((p) => p.durationDays > days).toList()
        ..sort(byPrice);
      final options = [...exact];
      if (longer.isNotEmpty &&
          (exact.isEmpty || longer.first.priceIdr <= exact.first.priceIdr)) {
        options.add(longer.first);
      }
      if (options.isNotEmpty) result.add(options..sort(byPrice));
    }
    return result;
  }

  @override
  Widget build(BuildContext context) {
    final wide = MediaQuery.of(context).size.width >= 820;
    final ready = !widget.loading && widget.error == null;

    // Susun pilihan yang tersedia; pilihan lama yang sudah tidak ada diganti.
    final hasFixed = widget.packages.any((p) => !p.unlimited);
    final hasUnlimited = widget.packages.any((p) => p.unlimited);
    final unlimited = (_unlimited && hasUnlimited) || !hasFixed;
    final pool = widget.packages.where((p) => p.unlimited == unlimited).toList();
    final durations = pool.map((p) => p.durationDays).toSet().toList()..sort();
    // Pertama dibuka: masa aktif dari paket termurah, supaya harga awal paling rendah.
    final days = durations.contains(_days) || pool.isEmpty
        ? _days
        : pool.reduce((a, b) => b.priceIdr < a.priceIdr ? b : a).durationDays;
    final groups = _groups(pool, days);
    final all = [for (final g in groups) ...g];
    // Pertahankan pilihan; kalau tidak ada, cari kuota yang sama, lalu termurah.
    EsimPackage? selected;
    if (all.isNotEmpty) {
      final sameSize = all.where((p) => _sizeOf(p) == _size).toList()
        ..sort((a, b) => a.priceIdr.compareTo(b.priceIdr));
      selected = all.contains(_sel)
          ? _sel
          : sameSize.isNotEmpty
              ? sameSize.first
              : all.reduce((a, b) => b.priceIdr < a.priceIdr ? b : a);
    }
    final EsimPackage? chosen = ready ? selected : null;
    final label = chosen == null
        ? ''
        : '${_sizeLabel(unlimited, _sizeOf(chosen))} · ${chosen.durationDays} hari';

    Widget body;
    if (widget.loading) {
      body = const Center(
          child: CircularProgressIndicator(color: AppTheme.primary));
    } else if (widget.error != null) {
      body = Center(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Text(widget.error!, style: const TextStyle(color: _muted)),
          const SizedBox(height: 12),
          TextButton(onPressed: widget.onRetry, child: const Text('Coba lagi')),
        ]),
      );
    } else if (_regional && widget.bundleCount > 0) {
      body = Column(children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(14, 14, 14, 0),
          child: _coverageTabs(),
        ),
        Expanded(
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 900),
              child: widget.bundles,
            ),
          ),
        ),
      ]);
    } else {
      final chooser = _card(Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('Pilih paketmu',
              style: TextStyle(
                  fontSize: 20, fontWeight: FontWeight.bold, color: _ink)),
          if (widget.bundleCount > 0) ...[
            const SizedBox(height: 14),
            _coverageTabs(),
          ],
          if (chosen == null) ...[
            const SizedBox(height: 16),
            const Text('Belum ada paket tersedia.',
                style: TextStyle(color: _muted)),
          ] else ...[
            _heading('Jenis paket'),
            _wrap([
              if (hasFixed)
                _choice('Kuota tetap', null, !unlimited,
                    () => setState(() { _unlimited = false; _sel = null; _open = null; })),
              if (hasUnlimited)
                _choice('Unlimited', null, unlimited,
                    () => setState(() { _unlimited = true; _sel = null; _open = null; })),
            ]),
            _heading('Masa aktif'),
            _wrap([
              for (final d in durations)
                _choice('$d hari', null, d == days,
                    () => setState(() { _days = d; _sel = null; _open = null; })),
            ]),
            _heading('Pilih kuota'),
            for (final g in groups) _planGroup(g, unlimited, chosen),
          ],
        ],
      ));

      final summary = chosen == null
          ? const SizedBox.shrink()
          : _card(Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Text('Ringkasan paket',
                    style: TextStyle(
                        fontSize: 20,
                        fontWeight: FontWeight.bold,
                        color: _ink)),
                const SizedBox(height: 12),
                _row('Destinasi', widget.countryName),
                _row('Paket', label),
                _row('Jaringan', chosen.speed),
                if (chosen.premiumTier.isNotEmpty)
                  _row('Premium', chosen.premiumTier),
                _row('Hotspot', chosen.hotspot ? 'Bisa' : 'Tidak'),
                const Divider(color: _line, height: 24),
                Row(children: [
                  const Text('Total', style: TextStyle(color: _muted)),
                  const Spacer(),
                  Text(widget.price(chosen.priceIdr),
                      style: const TextStyle(
                          fontSize: 26,
                          fontWeight: FontWeight.bold,
                          color: _sea)),
                ]),
                if (wide) ...[
                  const SizedBox(height: 14),
                  _buyButton(chosen),
                ],
                const SizedBox(height: 12),
                const Text(
                    'Tanpa daftar akun · Bayar dalam rupiah · eSIM dikirim ke email',
                    style: TextStyle(fontSize: 12, color: _muted)),
              ],
            ));

      body = SingleChildScrollView(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 1100),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(14, 14, 14, 36),
              child: Column(children: [
                _hero(wide),
                const SizedBox(height: 18),
                if (wide)
                  Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Expanded(flex: 18, child: chooser),
                    const SizedBox(width: 20),
                    Expanded(flex: 10, child: summary),
                  ])
                else ...[
                  SizedBox(width: double.infinity, child: chooser),
                  const SizedBox(height: 14),
                  summary,
                ],
              ]),
            ),
          ),
        ),
      );
    }

    return Scaffold(
      backgroundColor: _bg,
      body: SafeArea(
        child: Column(children: [
          _header(),
          Expanded(child: body),
        ]),
      ),
      bottomNavigationBar: !wide && !_regional && chosen != null
          ? _bottomBar(chosen, label)
          : null,
    );
  }

  Widget _header() => Container(
        decoration: const BoxDecoration(
          color: Colors.white,
          border: Border(bottom: BorderSide(color: _line)),
        ),
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 1100),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
              child: Row(children: [
                InkWell(
                  onTap: widget.onHome,
                  child: Image.asset('assets/images/wordmark.webp',
                      height: 30,
                      errorBuilder: (_, __, ___) => const Text('GohoSIM',
                          style: TextStyle(
                              fontSize: 22,
                              fontWeight: FontWeight.bold,
                              color: _sea))),
                ),
                const Spacer(),
                TextButton.icon(
                  onPressed: widget.onAllCountries,
                  icon: const Icon(Icons.arrow_back, size: 18, color: _sea),
                  label: const Text('Semua negara',
                      style:
                          TextStyle(color: _sea, fontWeight: FontWeight.w600)),
                ),
              ]),
            ),
          ),
        ),
      );

  Widget _hero(bool wide) {
    final photo = 'assets/images/hero_${widget.countryCode.toLowerCase()}.jpg';
    return ClipRRect(
      borderRadius: BorderRadius.circular(18),
      child: SizedBox(
        height: wide ? 180 : 140,
        width: double.infinity,
        child: Stack(fit: StackFit.expand, children: [
          // Negara tanpa foto memakai warna polos.
          Image.asset(photo,
              fit: BoxFit.cover,
              alignment: const Alignment(0.4, 0),
              errorBuilder: (_, __, ___) =>
                  const ColoredBox(color: Color(0xFF0B3449))),
          const DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                  colors: [Color(0xD004192C), Color(0x2004192C)]),
            ),
          ),
          Padding(
            padding: EdgeInsets.symmetric(horizontal: wide ? 34 : 20),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(children: [
                  if (widget.flag.isNotEmpty) ...[
                    FlagView(widget.flag, size: wide ? 30 : 24),
                    const SizedBox(width: 10),
                  ],
                  Flexible(
                    child: Text(widget.countryName,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                            color: Colors.white,
                            fontSize: wide ? 36 : 30,
                            fontWeight: FontWeight.bold)),
                  ),
                ]),
                const SizedBox(height: 4),
                const Text('eSIM data untuk perjalanan',
                    style: TextStyle(
                        color: Colors.white, fontWeight: FontWeight.w600)),
              ],
            ),
          ),
        ]),
      ),
    );
  }

  Widget _card(Widget child) => Container(
        padding: const EdgeInsets.all(20),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: _line),
        ),
        child: child,
      );

  Widget _heading(String text) => Padding(
        padding: const EdgeInsets.only(top: 20, bottom: 9),
        child: Text(text,
            style: const TextStyle(fontWeight: FontWeight.bold, color: _ink)),
      );

  Widget _wrap(List<Widget> children) =>
      Wrap(spacing: 9, runSpacing: 9, children: children);

  Widget _choice(String title, String? sub, bool active, VoidCallback onTap) {
    return Material(
      color: active ? const Color(0xFFE6F8F6) : Colors.white,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(
            color: active ? AppTheme.primary : const Color(0xFFD5E1E6),
            width: 1.5),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 11),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(title,
                  style: TextStyle(
                      color: active ? const Color(0xFF006966) : _ink,
                      fontWeight:
                          active ? FontWeight.bold : FontWeight.normal)),
              if (sub != null)
                Text(sub,
                    style: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.bold,
                        color: _sea)),
            ],
          ),
        ),
      ),
    );
  }

  void _select(EsimPackage p) => setState(() {
        _sel = p;
        _size = _sizeOf(p);
      });

  Widget _radio(bool active, double size) => Icon(
      active ? Icons.radio_button_checked : Icons.radio_button_unchecked,
      size: size,
      color: active ? AppTheme.primary : const Color(0xFFB9C9D0));

  Widget _price(int value, double size) => Text(widget.price(value),
      style:
          TextStyle(fontSize: size, fontWeight: FontWeight.bold, color: _sea));

  // Badge jaringan, lalu keterangan singkat di sebelahnya.
  Widget _details(EsimPackage p, List<String> notes) => Wrap(
        spacing: 7,
        runSpacing: 4,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          _badge(p.speed, p.supplier),
          for (final note in notes)
            if (note.isNotEmpty)
              Text(note, style: const TextStyle(fontSize: 12, color: _muted)),
        ],
      );

  Widget _detailLink(EsimPackage p) => InkWell(
        onTap: () => _showDetail(p),
        borderRadius: BorderRadius.circular(8),
        child: const Padding(
          padding: EdgeInsets.fromLTRB(8, 6, 0, 2),
          child: Text('Detail',
              style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: _sea,
                  decoration: TextDecoration.underline)),
        ),
      );

  void _showDetail(EsimPackage p) {
    final operators = _operators(p);
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.white,
      constraints: const BoxConstraints(maxWidth: 560),
      shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
      builder: (sheet) => SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 18, 20, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                  '${widget.countryName} · ${_sizeLabel(p.unlimited, _sizeOf(p))}',
                  style: const TextStyle(
                      fontSize: 19,
                      fontWeight: FontWeight.bold,
                      color: _ink)),
              const SizedBox(height: 10),
              _row('Masa aktif', '${p.durationDays} hari'),
              _row('Jaringan', p.speed),
              if (operators.isNotEmpty) _row('Operator', operators),
              _row('Hotspot', p.hotspot ? 'Bisa' : 'Tidak'),
              if (p.premiumTier.isNotEmpty) _row('Premium', p.premiumTier),
              if (p.fup.isNotEmpty) _row('Batas wajar (FUP)', p.fup),
              if (p.shelfDays > 0)
                _row('Pasang sebelum', '${p.shelfDays} hari sejak pembelian'),
              const Divider(color: _line, height: 24),
              Row(children: [
                const Text('Harga', style: TextStyle(color: _muted)),
                const Spacer(),
                _price(p.priceIdr, 22),
              ]),
              const SizedBox(height: 14),
              ElevatedButton(
                onPressed: () {
                  Navigator.pop(sheet);
                  _select(p);
                },
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppTheme.cta,
                  foregroundColor: Colors.white,
                  minimumSize: const Size(double.infinity, 48),
                  shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12)),
                ),
                child: const Text('Pilih paket ini',
                    style:
                        TextStyle(fontSize: 15, fontWeight: FontWeight.bold)),
              ),
              TextButton(
                onPressed: () => Navigator.pop(sheet),
                child: const Text('Tutup', style: TextStyle(color: _muted)),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _planGroup(
      List<EsimPackage> options, bool unlimited, EsimPackage chosen) {
    final active = options.contains(chosen);
    final shown = active ? chosen : options.first;
    final size = _sizeOf(options.first);
    // Pilihan baru terlihat setelah barisnya diklik.
    final expanded = active && options.length > 1 && _open == size;
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Material(
        color: active ? const Color(0xFFE6F8F6) : Colors.white,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
          side: BorderSide(
              color: active ? AppTheme.primary : const Color(0xFFD5E1E6),
              width: 1.5),
        ),
        clipBehavior: Clip.antiAlias,
        child: Column(children: [
          InkWell(
            onTap: () {
              _select(shown);
              setState(() => _open = expanded ? null : size);
            },
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
              child: Row(children: [
                _radio(active, 20),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(_sizeLabel(unlimited, _sizeOf(shown)),
                          style: const TextStyle(
                              fontWeight: FontWeight.bold, color: _ink)),
                      const SizedBox(height: 4),
                      Row(mainAxisSize: MainAxisSize.min, children: [
                        _badge(shown.speed, shown.supplier),
                        // Panah: ada lebih dari satu pilihan di baris ini.
                        if (options.length > 1) ...[
                          const SizedBox(width: 4),
                          Icon(
                              expanded
                                  ? Icons.keyboard_arrow_up
                                  : Icons.keyboard_arrow_down,
                              size: 20,
                              color: _muted),
                        ],
                      ]),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    _price(shown.priceIdr, 16),
                    _detailLink(shown),
                  ],
                ),
              ]),
            ),
          ),
          if (expanded)
            Container(
              width: double.infinity,
              padding: const EdgeInsets.fromLTRB(46, 0, 14, 14),
              child: LayoutBuilder(builder: (_, box) {
                final columns = box.maxWidth >= 480 ? 3 : 2;
                final width = (box.maxWidth - 9 * (columns - 1)) / columns;
                return Wrap(
                  spacing: 9,
                  runSpacing: 9,
                  children: [
                    for (final p in options)
                      SizedBox(
                          width: width,
                          child: _optionBox(p, p == chosen,
                              options.any((o) => o.premiumTier.isNotEmpty))),
                  ],
                );
              }),
            ),
        ]),
      ),
    );
  }

  Widget _optionBox(EsimPackage p, bool active, bool compare) => Material(
        color: Colors.white,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
          side: BorderSide(
              color: active ? AppTheme.primary : const Color(0xFFD5E1E6),
              width: active ? 2 : 1),
        ),
        child: InkWell(
          borderRadius: BorderRadius.circular(12),
          onTap: () => _select(p),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                _details(p, ['${p.durationDays} hari']),
                if (compare) ...[
                  const SizedBox(height: 5),
                  Text(
                      p.premiumTier.isNotEmpty
                          ? '⭐ ${p.premiumTier}'
                          : 'Standar',
                      style: const TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.bold,
                          color: _ink)),
                ],
                const SizedBox(height: 6),
                Row(children: [
                  Expanded(child: _price(p.priceIdr, 15)),
                  _detailLink(p),
                ]),
              ],
            ),
          ),
        ),
      );

  Widget _coverageTabs() => _wrap([
        _choice(widget.countryName, null, !_regional,
            () => setState(() => _regional = false)),
        _choice('Multi negara (${widget.bundleCount})', null, _regional,
            () => setState(() => _regional = true)),
      ]);

  Widget _row(String label, String value) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 5),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(label, style: const TextStyle(color: _muted)),
          const SizedBox(width: 12),
          Expanded(
            child: Text(value,
                textAlign: TextAlign.right,
                style:
                    const TextStyle(fontWeight: FontWeight.bold, color: _ink)),
          ),
        ]),
      );

  Widget _buyButton(EsimPackage p) => ElevatedButton(
        onPressed: () => widget.onBuy(p),
        style: ElevatedButton.styleFrom(
          backgroundColor: AppTheme.cta,
          foregroundColor: Colors.white,
          minimumSize: const Size(150, 50),
          shape:
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        ),
        child: const Text('Beli sekarang',
            style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
      );

  Widget _bottomBar(EsimPackage p, String label) => Container(
        decoration: const BoxDecoration(
          color: Colors.white,
          border: Border(top: BorderSide(color: _line)),
        ),
        child: SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 10, 16, 10),
            child: Row(children: [
              Expanded(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(label,
                        style: const TextStyle(fontSize: 12, color: _muted)),
                    Text(widget.price(p.priceIdr),
                        style: const TextStyle(
                            fontSize: 21,
                            fontWeight: FontWeight.bold,
                            color: _sea)),
                  ],
                ),
              ),
              _buyButton(p),
            ]),
          ),
        ),
      );
}
