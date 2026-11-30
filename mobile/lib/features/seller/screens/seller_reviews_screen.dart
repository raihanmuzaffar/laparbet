import 'package:flutter/material.dart';

import '../../../core/constants/app_colors.dart';
import '../../../core/widgets/app_notice.dart';
import '../../../core/widgets/customer_ui.dart';
import '../../../core/widgets/reveal.dart';
import '../../../core/widgets/skeleton.dart';
import '../seller_store.dart';
import '../widgets/seller_widgets.dart';

class SellerReviewsScreen extends StatelessWidget {
  const SellerReviewsScreen({super.key, required this.store});

  final SellerStore store;

  void _reply(BuildContext context, Review review) {
    final controller = TextEditingController(text: review.reply ?? '');
    var submitting = false;
    String? error;

    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: cream,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
      builder: (sheetContext) => StatefulBuilder(
        builder: (sheetContext, setSheetState) => Padding(
          padding: EdgeInsets.fromLTRB(
            20,
            20,
            20,
            16 + MediaQuery.of(sheetContext).viewInsets.bottom + MediaQuery.of(sheetContext).padding.bottom,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Balas ${review.name}',
                style: const TextStyle(color: ink, fontSize: 18, fontWeight: FontWeight.w800),
              ),
              if (review.text.isNotEmpty) ...[
                const SizedBox(height: 4),
                Text(
                  review.text,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(color: muted, fontSize: 13, height: 1.35),
                ),
              ],
              const SizedBox(height: 14),
              TextField(
                controller: controller,
                enabled: !submitting,
                autofocus: true,
                maxLines: 3,
                maxLength: 2000,
                textCapitalization: TextCapitalization.sentences,
                decoration: const InputDecoration(
                  hintText: 'Tulis balasan yang sopan dan singkat',
                ),
              ),
              if (error != null) ...[
                const SizedBox(height: 6),
                Text(
                  error!,
                  style: const TextStyle(color: coral, fontSize: 12.5, fontWeight: FontWeight.w600),
                ),
              ],
              const SizedBox(height: 8),
              AppButton(
                label: 'Kirim balasan',
                loading: submitting,
                onPressed: submitting
                    ? null
                    : () async {
                        final text = controller.text.trim();
                        if (text.isEmpty) {
                          setSheetState(() => error = 'Tulis balasan terlebih dahulu.');
                          return;
                        }
                        setSheetState(() {
                          submitting = true;
                          error = null;
                        });
                        final err = await store.reply(review, text);
                        if (!sheetContext.mounted) return;
                        if (err != null) {
                          setSheetState(() {
                            submitting = false;
                            error = err;
                          });
                          return;
                        }
                        Navigator.of(sheetContext).pop();
                        if (context.mounted) {
                          showAppNotice(context, 'Balasan ulasan berhasil disimpan.');
                        }
                      },
              ),
            ],
          ),
        ),
      ),
    ).whenComplete(controller.dispose);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: cream,
      appBar: const CustomerAppBar(title: 'Ulasan pelanggan'),
      body: ListenableBuilder(
        listenable: store,
        builder: (context, _) {
          final reviews = store.reviews;
          final total = store.reviewCount;
          final counts = store.ratingCounts();

          return RefreshIndicator(
            color: burgundy,
            onRefresh: store.loadReviews,
            child: store.reviewsLoading && reviews.isEmpty
                ? const SkeletonPulse(
                    child: Padding(
                      padding: EdgeInsets.fromLTRB(20, 8, 20, 0),
                      child: Column(
                        children: [
                          SkeletonBox(height: 140, radius: 20),
                          SizedBox(height: 14),
                          SkeletonBox(height: 110, radius: 20),
                          SizedBox(height: 12),
                          SkeletonBox(height: 110, radius: 20),
                        ],
                      ),
                    ),
                  )
                : store.reviewsError != null && reviews.isEmpty
                    ? ListView(
                        padding: const EdgeInsets.fromLTRB(20, 12, 20, 28),
                        physics: const AlwaysScrollableScrollPhysics(),
                        children: [
                          EmptyPanel(
                            icon: Icons.cloud_off_rounded,
                            title: 'Ulasan belum bisa dimuat',
                            body: store.reviewsError!,
                            actionLabel: 'Coba lagi',
                            onAction: store.loadReviews,
                          ),
                        ],
                      )
                    : ListView(
                        padding: const EdgeInsets.fromLTRB(20, 4, 20, 28),
                        physics: const AlwaysScrollableScrollPhysics(),
                        children: [
                          Reveal(
                            child: SellerCard(
                              padding: const EdgeInsets.all(18),
                              child: Row(
                                children: [
                                  Column(
                                    children: [
                                      Text(
                                        store.averageRating
                                            .toStringAsFixed(1)
                                            .replaceAll('.', ','),
                                        style: const TextStyle(
                                          color: ink,
                                          fontSize: 40,
                                          height: 1,
                                          fontWeight: FontWeight.w800,
                                          letterSpacing: -1.5,
                                        ),
                                      ),
                                      const SizedBox(height: 8),
                                      StarRow(stars: store.averageRating.round(), size: 16),
                                      const SizedBox(height: 6),
                                      Text(
                                        '$total ulasan',
                                        style: const TextStyle(color: muted, fontSize: 12),
                                      ),
                                    ],
                                  ),
                                  const SizedBox(width: 22),
                                  Expanded(
                                    child: Column(
                                      children: [
                                        for (var i = 0; i < 5; i++)
                                          Padding(
                                            padding: const EdgeInsets.symmetric(vertical: 3),
                                            child: Row(
                                              children: [
                                                SizedBox(
                                                  width: 12,
                                                  child: Text(
                                                    '${5 - i}',
                                                    style: const TextStyle(
                                                      color: muted,
                                                      fontSize: 12,
                                                    ),
                                                  ),
                                                ),
                                                const SizedBox(width: 8),
                                                Expanded(
                                                  child: TweenAnimationBuilder<double>(
                                                    tween: Tween(
                                                      begin: 0,
                                                      end: total <= 0 ? 0 : counts[i] / total,
                                                    ),
                                                    duration: Duration(milliseconds: 600 + i * 90),
                                                    curve: Curves.easeOutCubic,
                                                    builder: (context, v, _) => ClipRRect(
                                                      borderRadius: BorderRadius.circular(4),
                                                      child: LinearProgressIndicator(
                                                        value: v,
                                                        minHeight: 6,
                                                        color: const Color(0xFFF0A24B),
                                                        backgroundColor: const Color(0xFFF6E6E3),
                                                      ),
                                                    ),
                                                  ),
                                                ),
                                              ],
                                            ),
                                          ),
                                      ],
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                          const SizedBox(height: 16),
                          if (reviews.isEmpty)
                            const EmptyPanel(
                              icon: Icons.rate_review_outlined,
                              title: 'Belum ada ulasan',
                              body: 'Ulasan dari pelanggan yang sudah memesan akan muncul di sini.',
                            )
                          else
                            for (var i = 0; i < reviews.length; i++)
                              Padding(
                                padding: const EdgeInsets.only(bottom: 12),
                                child: Reveal(
                                  delay: Duration(milliseconds: 70 * (i < 5 ? i + 1 : 6)),
                                  child: _ReviewCard(
                                    review: reviews[i],
                                    onReply: () => _reply(context, reviews[i]),
                                  ),
                                ),
                              ),
                        ],
                      ),
          );
        },
      ),
    );
  }
}

class _ReviewCard extends StatelessWidget {
  const _ReviewCard({required this.review, required this.onReply});

  final Review review;
  final VoidCallback onReply;

  @override
  Widget build(BuildContext context) {
    final initial = review.name.trim().isNotEmpty
        ? review.name.trim().substring(0, 1).toUpperCase()
        : 'P';

    return SellerCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              CircleAvatar(
                radius: 17,
                backgroundColor: dustyPink,
                child: Text(
                  initial,
                  style: const TextStyle(color: burgundy, fontWeight: FontWeight.w800),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      review.name,
                      style: const TextStyle(color: ink, fontSize: 14, fontWeight: FontWeight.w800),
                    ),
                    const SizedBox(height: 2),
                    StarRow(stars: review.stars, size: 14),
                  ],
                ),
              ),
              Text(review.when, style: const TextStyle(color: muted, fontSize: 12)),
            ],
          ),
          if (review.text.isNotEmpty) ...[
            const SizedBox(height: 10),
            Text(review.text, style: const TextStyle(color: ink, fontSize: 13.5, height: 1.45)),
          ],
          const SizedBox(height: 10),
          AnimatedSize(
            duration: const Duration(milliseconds: 240),
            curve: Curves.easeOutCubic,
            alignment: Alignment.topCenter,
            child: (review.reply == null || review.reply!.isEmpty)
                ? Align(
                    alignment: Alignment.centerLeft,
                    child: TextButton.icon(
                      onPressed: onReply,
                      icon: const Icon(Icons.reply_rounded, size: 18),
                      label: const Text('Balas'),
                      style: TextButton.styleFrom(
                        foregroundColor: burgundy,
                        padding: EdgeInsets.zero,
                        minimumSize: const Size(0, 32),
                        textStyle: const TextStyle(fontSize: 13, fontWeight: FontWeight.w800),
                      ),
                    ),
                  )
                : Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: dustyPink.withValues(alpha: 0.6),
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            const Expanded(
                              child: Text(
                                'Balasan warung',
                                style: TextStyle(
                                  color: burgundy,
                                  fontSize: 12,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                            ),
                            GestureDetector(
                              onTap: onReply,
                              child: const Text(
                                'Ubah',
                                style: TextStyle(
                                  color: burgundy,
                                  fontSize: 12,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 4),
                        Text(
                          review.reply!,
                          style: const TextStyle(color: ink, fontSize: 13, height: 1.4),
                        ),
                      ],
                    ),
                  ),
          ),
        ],
      ),
    );
  }
}
