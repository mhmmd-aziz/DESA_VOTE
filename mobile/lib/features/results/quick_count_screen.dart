import 'dart:convert';
import 'dart:typed_data';
import 'package:flutter/material.dart';
import '../../core/api_service.dart';
import '../../core/theme.dart';

class QuickCountScreen extends StatefulWidget {
  final int? electionId;

  const QuickCountScreen({super.key, this.electionId});

  @override
  State<QuickCountScreen> createState() => _QuickCountScreenState();
}

class _QuickCountScreenState extends State<QuickCountScreen> {
  bool _isLoading = true;
  String? _errorMessage;
  Map<String, dynamic>? _data;

  @override
  void initState() {
    super.initState();
    _loadResults();
  }

  Future<void> _loadResults() async {
    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });

    final res = await ApiService.getPublicResults(electionId: widget.electionId);
    if (!mounted) return;

    if (res['success'] == true && res['data'] is Map) {
      setState(() {
        _data = Map<String, dynamic>.from(res['data'] as Map);
        _isLoading = false;
      });
    } else {
      setState(() {
        _errorMessage = res['message'] ?? 'Gagal memuat hasil hitung cepat.';
        _isLoading = false;
      });
    }
  }

  Uint8List? _decodePhoto(dynamic rawPhoto) {
    if (rawPhoto == null) return null;
    final str = rawPhoto.toString().trim();
    if (str.isEmpty) return null;
    try {
      final b64 = str.contains(',') ? str.split(',').last : str;
      return base64Decode(b64);
    } catch (_) {
      return null;
    }
  }

  @override
  Widget build(BuildContext context) {
    final electionName = _data?['election_name']?.toString() ?? 'Pemilihan Geuchik Gampong';
    final electionStatus = _data?['election_status']?.toString() ?? '-';
    final quickCountReleased = _data?['quick_count_released'] == true;
    final resultsVisible = _data?['results_visible'] != false;
    final hiddenMessage = _data?['message']?.toString();
    final totalVoters = (_data?['total_voters'] as num?)?.toInt();
    final totalVoted = (_data?['total_voted'] as num?)?.toInt() ?? 0;
    final totalNotVoted = (_data?['total_not_voted'] as num?)?.toInt();
    final participationRate = (_data?['participation_rate'] as num?)?.toDouble() ?? 0.0;
    final blockchainConfirmed = (_data?['blockchain_confirmed'] as num?)?.toInt() ?? 0;
    final rawResults = _data?['results'] is List ? _data!['results'] as List : [];
    final results = rawResults
        .whereType<Map>()
        .map((e) => Map<String, dynamic>.from(e))
        .toList()
      ..sort((a, b) => ((b['vote_count'] as num?)?.toInt() ?? 0)
          .compareTo((a['vote_count'] as num?)?.toInt() ?? 0));
    final topVotes = results.isNotEmpty ? ((results.first['vote_count'] as num?)?.toInt() ?? 0) : 0;

    return Scaffold(
      backgroundColor: const Color(0xFFF8FAFC),
      appBar: AppBar(
        backgroundColor: Colors.white,
        elevation: 0,
        scrolledUnderElevation: 0,
        title: const Text(
          'Hitung Cepat (Quick Count)',
          style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800, color: Color(0xFF0F172A)),
        ),
        actions: [
          IconButton(
            onPressed: _loadResults,
            icon: const Icon(Icons.refresh_rounded, color: Color(0xFF475569)),
            tooltip: 'Perbarui Data',
          ),
        ],
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator(color: AppTheme.primaryColor))
          : _errorMessage != null
              ? Center(
                  child: Padding(
                    padding: const EdgeInsets.all(24.0),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(Icons.cloud_off_rounded, size: 54, color: Color(0xFFDC2626)),
                        const SizedBox(height: 14),
                        Text(
                          _errorMessage!,
                          textAlign: TextAlign.center,
                          style: const TextStyle(color: Color(0xFF334155), fontSize: 14),
                        ),
                        const SizedBox(height: 18),
                        ElevatedButton.icon(
                          onPressed: _loadResults,
                          icon: const Icon(Icons.refresh_rounded),
                          label: const Text('Coba Lagi'),
                        ),
                      ],
                    ),
                  ),
                )
              : RefreshIndicator(
                  onRefresh: _loadResults,
                  color: AppTheme.primaryColor,
                  child: ListView(
                    padding: const EdgeInsets.all(20),
                    children: [
                      // Ringkasan Pemilihan
                      Container(
                        padding: const EdgeInsets.all(20),
                        decoration: BoxDecoration(
                          gradient: const LinearGradient(
                            colors: [Color(0xFFDC2626), Color(0xFF991B1B)],
                            begin: Alignment.topLeft,
                            end: Alignment.bottomRight,
                          ),
                          borderRadius: BorderRadius.circular(20),
                          boxShadow: [
                            BoxShadow(
                              color: const Color(0xFFDC2626).withValues(alpha: 0.3),
                              blurRadius: 14,
                              offset: const Offset(0, 6),
                            ),
                          ],
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Expanded(
                                  child: Text(
                                    electionName,
                                    style: const TextStyle(
                                      color: Colors.white,
                                      fontSize: 16,
                                      fontWeight: FontWeight.w900,
                                    ),
                                  ),
                                ),
                                Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                                  decoration: BoxDecoration(
                                    color: Colors.white.withValues(alpha: 0.2),
                                    borderRadius: BorderRadius.circular(14),
                                  ),
                                  child: Text(
                                    quickCountReleased ? 'DIRILIS RESMI' : electionStatus.toUpperCase(),
                                    style: const TextStyle(
                                      color: Colors.white,
                                      fontSize: 10,
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 16),
                            Row(
                              children: [
                                _statPill(
                                  'Suara Masuk',
                                  resultsVisible
                                      ? (totalVoters != null ? '$totalVoted / $totalVoters' : '$totalVoted')
                                      : 'Ditutup',
                                ),
                                const SizedBox(width: 8),
                                _statPill(
                                  'Belum Pilih',
                                  resultsVisible && totalNotVoted != null ? '$totalNotVoted' : '-',
                                ),
                                const SizedBox(width: 8),
                                _statPill(
                                  'Partisipasi',
                                  resultsVisible ? '${participationRate.toStringAsFixed(1)}%' : '-',
                                ),
                                const SizedBox(width: 8),
                                _statPill('On-Chain', resultsVisible ? '$blockchainConfirmed' : '-'),
                              ],
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 22),

                      const Text(
                        'Perolehan Suara Kandidat',
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w800,
                          color: Color(0xFF0F172A),
                        ),
                      ),
                      const SizedBox(height: 4),
                      const Text(
                        'Data dihitung langsung dari surat suara anonim terenkripsi hash.',
                        style: TextStyle(fontSize: 12, color: Color(0xFF64748B)),
                      ),
                      const SizedBox(height: 14),

                      if (!resultsVisible)
                        Container(
                          padding: const EdgeInsets.all(24),
                          decoration: BoxDecoration(
                            color: Colors.white,
                            borderRadius: BorderRadius.circular(18),
                            border: Border.all(color: const Color(0xFFFDE68A)),
                          ),
                          child: Column(
                            children: [
                              const Icon(Icons.lock_clock_rounded, size: 48, color: Color(0xFFD97706)),
                              const SizedBox(height: 12),
                              const Text(
                                'Hasil Sementara Belum Dibuka',
                                style: TextStyle(
                                  fontSize: 15.5,
                                  fontWeight: FontWeight.w800,
                                  color: Color(0xFF0F172A),
                                ),
                              ),
                              const SizedBox(height: 6),
                              Text(
                                (hiddenMessage != null && hiddenMessage.isNotEmpty)
                                    ? hiddenMessage
                                    : 'Perolehan suara baru dibuka ke publik setelah pemungutan suara selesai.',
                                textAlign: TextAlign.center,
                                style: const TextStyle(fontSize: 13, color: Color(0xFF64748B), height: 1.45),
                              ),
                            ],
                          ),
                        )
                      else if (results.isEmpty)
                        Container(
                          padding: const EdgeInsets.all(28),
                          decoration: BoxDecoration(
                            color: Colors.white,
                            borderRadius: BorderRadius.circular(16),
                            border: Border.all(color: const Color(0xFFE2E8F0)),
                          ),
                          child: const Center(
                            child: Text(
                              'Belum ada data kandidat atau sesi pemilihan.',
                              style: TextStyle(color: Color(0xFF64748B)),
                            ),
                          ),
                        )
                      else
                        ...results.map((c) {
                          final candidateNo = c['candidate_number'] ?? '-';
                          final name = c['name']?.toString() ?? 'Kandidat #$candidateNo';
                          final vision = c['vision']?.toString();
                          final votes = (c['vote_count'] as num?)?.toInt() ?? 0;
                          final pct = (c['percentage'] as num?)?.toDouble() ?? 0.0;
                          final isLeading = topVotes > 0 && votes == topVotes;
                          final photoBytes = _decodePhoto(c['photo']);

                          return Container(
                            margin: const EdgeInsets.only(bottom: 14),
                            padding: const EdgeInsets.all(16),
                            decoration: BoxDecoration(
                              color: Colors.white,
                              borderRadius: BorderRadius.circular(18),
                              border: Border.all(
                                color: isLeading ? const Color(0xFFDC2626) : const Color(0xFFE2E8F0),
                                width: isLeading ? 1.8 : 1.0,
                              ),
                              boxShadow: [
                                BoxShadow(
                                  color: Colors.black.withValues(alpha: 0.04),
                                  blurRadius: 8,
                                  offset: const Offset(0, 2),
                                ),
                              ],
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  children: [
                                    ClipRRect(
                                      borderRadius: BorderRadius.circular(12),
                                      child: photoBytes != null
                                          ? Image.memory(
                                              photoBytes,
                                              width: 52,
                                              height: 52,
                                              fit: BoxFit.cover,
                                            )
                                          : Container(
                                              width: 52,
                                              height: 52,
                                              color: const Color(0xFFDC2626),
                                              alignment: Alignment.center,
                                              child: Text(
                                                '$candidateNo',
                                                style: const TextStyle(
                                                  color: Colors.white,
                                                  fontWeight: FontWeight.w900,
                                                  fontSize: 20,
                                                ),
                                              ),
                                            ),
                                    ),
                                    const SizedBox(width: 12),
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment: CrossAxisAlignment.start,
                                        children: [
                                          Row(
                                            children: [
                                              Container(
                                                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                                                decoration: BoxDecoration(
                                                  color: const Color(0xFFDC2626),
                                                  borderRadius: BorderRadius.circular(6),
                                                ),
                                                child: Text(
                                                  'NO. $candidateNo',
                                                  style: const TextStyle(
                                                    color: Colors.white,
                                                    fontSize: 10,
                                                    fontWeight: FontWeight.w900,
                                                  ),
                                                ),
                                              ),
                                              if (isLeading) ...[
                                                const SizedBox(width: 6),
                                                Container(
                                                  padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                                                  decoration: BoxDecoration(
                                                    color: const Color(0xFFECFDF5),
                                                    borderRadius: BorderRadius.circular(6),
                                                  ),
                                                  child: const Text(
                                                    'Unggul',
                                                    style: TextStyle(
                                                      color: Color(0xFF059669),
                                                      fontSize: 10,
                                                      fontWeight: FontWeight.bold,
                                                    ),
                                                  ),
                                                ),
                                              ],
                                            ],
                                          ),
                                          const SizedBox(height: 4),
                                          Text(
                                            name,
                                            style: const TextStyle(
                                              fontSize: 15,
                                              fontWeight: FontWeight.bold,
                                              color: Color(0xFF0F172A),
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                    Column(
                                      crossAxisAlignment: CrossAxisAlignment.end,
                                      children: [
                                        Text(
                                          '${pct.toStringAsFixed(1)}%',
                                          style: const TextStyle(
                                            fontSize: 18,
                                            fontWeight: FontWeight.w900,
                                            color: Color(0xFFDC2626),
                                          ),
                                        ),
                                        Text(
                                          '$votes suara',
                                          style: const TextStyle(
                                            fontSize: 12,
                                            color: Color(0xFF64748B),
                                            fontWeight: FontWeight.w600,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 10),
                                ClipRRect(
                                  borderRadius: BorderRadius.circular(8),
                                  child: LinearProgressIndicator(
                                    value: (pct / 100).clamp(0.0, 1.0),
                                    minHeight: 8,
                                    backgroundColor: const Color(0xFFF1F5F9),
                                    valueColor: AlwaysStoppedAnimation<Color>(
                                      isLeading ? const Color(0xFFDC2626) : const Color(0xFF64748B),
                                    ),
                                  ),
                                ),
                                if (vision != null && vision.isNotEmpty) ...[
                                  const SizedBox(height: 8),
                                  Text(
                                    vision,
                                    maxLines: 2,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(fontSize: 11.5, color: Color(0xFF64748B)),
                                  ),
                                ],
                              ],
                            ),
                          );
                        }),
                    ],
                  ),
                ),
    );
  }

  Widget _statPill(String label, String value) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
        decoration: BoxDecoration(
          color: Colors.white.withValues(alpha: 0.15),
          borderRadius: BorderRadius.circular(12),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(label, style: const TextStyle(color: Colors.white70, fontSize: 10.5)),
            const SizedBox(height: 2),
            Text(
              value,
              style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w900, fontSize: 13.5),
            ),
          ],
        ),
      ),
    );
  }
}
