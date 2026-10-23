import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../theme/app_colors.dart';
import 'scan_history.dart';
import 'scan_target.dart';

const Color _systemColor = Color(0xFF0A9DB8);
const Color _detailsColor = Color(0xFFFF9500);

class ScanHistoryPage extends StatefulWidget {
  const ScanHistoryPage({required this.entries, this.pageSize = 12, super.key})
    : assert(pageSize > 0);

  final List<ScanHistoryEntry> entries;
  final int pageSize;

  @override
  State<ScanHistoryPage> createState() => _ScanHistoryPageState();
}

class _ScanHistoryPageState extends State<ScanHistoryPage> {
  int _pageIndex = 0;

  int get _pageCount =>
      math.max(1, (widget.entries.length / widget.pageSize).ceil());

  List<ScanHistoryEntry> get _visibleEntries {
    final start = _pageIndex * widget.pageSize;
    final end = math.min(start + widget.pageSize, widget.entries.length);
    return widget.entries.sublist(start, end);
  }

  void _goToPage(int pageIndex) {
    if (pageIndex < 0 || pageIndex >= _pageCount) return;
    setState(() => _pageIndex = pageIndex);
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(
        leading: IconButton(
          tooltip: '返回',
          onPressed: () => Navigator.pop(context),
          icon: const Icon(Icons.arrow_back_rounded),
        ),
        title: const Text('扫描历史'),
        actions: <Widget>[
          Padding(
            padding: const EdgeInsets.only(right: 20),
            child: Center(
              child: Text(
                '共 ${widget.entries.length} 条',
                style: TextStyle(color: colors.onSurfaceVariant, fontSize: 13),
              ),
            ),
          ),
        ],
      ),
      body:
          widget.entries.isEmpty
              ? const _EmptyHistory()
              : Column(
                children: <Widget>[
                  Expanded(
                    child: ListView.separated(
                      padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
                      itemCount: _visibleEntries.length,
                      separatorBuilder:
                          (BuildContext context, int index) =>
                              const SizedBox(height: 8),
                      itemBuilder: (BuildContext context, int index) {
                        return _HistoryRow(entry: _visibleEntries[index]);
                      },
                    ),
                  ),
                  _PaginationBar(
                    pageIndex: _pageIndex,
                    pageCount: _pageCount,
                    onPrevious: () => _goToPage(_pageIndex - 1),
                    onNext: () => _goToPage(_pageIndex + 1),
                  ),
                ],
              ),
    );
  }
}

class _HistoryRow extends StatelessWidget {
  const _HistoryRow({required this.entry});

  final ScanHistoryEntry entry;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final target = resolveScanTarget(entry.value);
    final (icon, color) = switch (target.destination) {
      ScanDestination.wechat => (
        Icons.chat_bubble_rounded,
        const Color(0xFF20C05C),
      ),
      ScanDestination.alipay => (
        Icons.account_balance_wallet_rounded,
        const Color(0xFF1677FF),
      ),
      ScanDestination.web => (Icons.language_rounded, AppColors.brand),
      ScanDestination.wifi => (Icons.wifi_rounded, const Color(0xFF7C5CFF)),
      ScanDestination.passkey => (Icons.key_rounded, const Color(0xFF0FA968)),
      ScanDestination.authenticator => (
        Icons.verified_user_rounded,
        const Color(0xFF0FA968),
      ),
      ScanDestination.esim => (Icons.sim_card_rounded, _systemColor),
      ScanDestination.contact => (Icons.person_add_rounded, _systemColor),
      ScanDestination.event => (Icons.event_rounded, _systemColor),
      ScanDestination.phone => (Icons.call_rounded, _systemColor),
      ScanDestination.sms => (Icons.sms_rounded, _systemColor),
      ScanDestination.email => (Icons.mail_rounded, _systemColor),
      ScanDestination.map => (Icons.place_rounded, _systemColor),
      ScanDestination.product => (Icons.shopping_bag_rounded, _detailsColor),
      ScanDestination.boardingPass => (Icons.flight_rounded, _detailsColor),
      ScanDestination.invoice => (Icons.receipt_long_rounded, _detailsColor),
      ScanDestination.text => (Icons.notes_rounded, const Color(0xFF8E8E93)),
    };

    return Material(
      color: colors.surfaceContainerLow,
      borderRadius: BorderRadius.circular(18),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 12, 6, 12),
        child: Row(
          children: <Widget>[
            Container(
              width: 42,
              height: 42,
              decoration: BoxDecoration(
                color: color.withValues(alpha: 0.16),
                borderRadius: BorderRadius.circular(13),
              ),
              child: Icon(icon, color: color, size: 21),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text(
                    entry.value,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: colors.onSurface,
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                      height: 1.35,
                    ),
                  ),
                  const SizedBox(height: 5),
                  Text(
                    '${target.destinationLabel}  ·  ${_formatTime(entry.scannedAt)}',
                    style: TextStyle(
                      color: colors.onSurfaceVariant,
                      fontSize: 12,
                    ),
                  ),
                ],
              ),
            ),
            IconButton(
              tooltip: '复制结果',
              onPressed: () async {
                await Clipboard.setData(ClipboardData(text: entry.value));
                if (!context.mounted) return;
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(
                    content: Text('已复制扫码结果'),
                    duration: Duration(seconds: 1),
                  ),
                );
              },
              icon: const Icon(Icons.content_copy_rounded, size: 19),
            ),
          ],
        ),
      ),
    );
  }
}

class _PaginationBar extends StatelessWidget {
  const _PaginationBar({
    required this.pageIndex,
    required this.pageCount,
    required this.onPrevious,
    required this.onNext,
  });

  final int pageIndex;
  final int pageCount;
  final VoidCallback onPrevious;
  final VoidCallback onNext;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return SafeArea(
      top: false,
      child: Container(
        padding: const EdgeInsets.fromLTRB(20, 10, 20, 12),
        decoration: BoxDecoration(
          color: colors.surfaceContainer,
          border: Border(top: BorderSide(color: colors.outlineVariant)),
        ),
        child: Row(
          children: <Widget>[
            Expanded(
              child: OutlinedButton.icon(
                onPressed: pageIndex > 0 ? onPrevious : null,
                icon: const Icon(Icons.chevron_left_rounded),
                label: const Text('上一页'),
              ),
            ),
            const SizedBox(width: 16),
            Text(
              '第 ${pageIndex + 1} / $pageCount 页',
              style: const TextStyle(fontWeight: FontWeight.w700),
            ),
            const SizedBox(width: 16),
            Expanded(
              child: FilledButton.icon(
                onPressed: pageIndex + 1 < pageCount ? onNext : null,
                iconAlignment: IconAlignment.end,
                icon: const Icon(Icons.chevron_right_rounded),
                label: const Text('下一页'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _EmptyHistory extends StatelessWidget {
  const _EmptyHistory();

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          Icon(
            Icons.history_rounded,
            size: 56,
            color: colors.onSurfaceVariant.withValues(alpha: 0.58),
          ),
          const SizedBox(height: 16),
          Text(
            '暂无扫描记录',
            style: TextStyle(
              color: colors.onSurface,
              fontSize: 17,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            '完成扫码后，结果会按时间显示在这里',
            style: TextStyle(color: colors.onSurfaceVariant),
          ),
        ],
      ),
    );
  }
}

String _formatTime(DateTime time) {
  String twoDigits(int value) => value.toString().padLeft(2, '0');
  return '${twoDigits(time.month)}-${twoDigits(time.day)} '
      '${twoDigits(time.hour)}:${twoDigits(time.minute)}';
}
