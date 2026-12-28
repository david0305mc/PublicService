import 'package:material_ui/material_ui.dart';

import 'support_purchase.dart';

class SupportScope extends InheritedWidget {
  const SupportScope({super.key, required this.purchase, required super.child});
  final SupportPurchase purchase;

  static SupportPurchase of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<SupportScope>()!.purchase;

  @override
  bool updateShouldNotify(SupportScope oldWidget) =>
      oldWidget.purchase != purchase;
}

class SupportPage extends StatefulWidget {
  const SupportPage({super.key, required this.purchase});
  final SupportPurchase purchase;

  @override
  State<SupportPage> createState() => _SupportPageState();
}

class _SupportPageState extends State<SupportPage> {
  @override
  void initState() {
    super.initState();
    widget.purchase.load();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('스마트 기출 후원')),
    body: SafeArea(
      child: ListenableBuilder(
        listenable: widget.purchase,
        builder: (context, _) {
          final purchase = widget.purchase;
          return Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 600),
              child: ListView(
                padding: const EdgeInsets.all(24),
                children: [
                  const SizedBox(height: 20),
                  Icon(
                    Icons.favorite_rounded,
                    size: 56,
                    color: Theme.of(context).colorScheme.primary,
                  ),
                  const SizedBox(height: 24),
                  const Text(
                    '함께 이어가는 스마트 기출',
                    textAlign: TextAlign.center,
                    style: TextStyle(fontSize: 25, fontWeight: FontWeight.w800),
                  ),
                  const SizedBox(height: 16),
                  const Text(
                    '보내주신 후원금은 스마트 기출의 안정적인 서비스 운영과 유지보수 등 운영비에 소중히 사용하겠습니다.',
                    textAlign: TextAlign.center,
                    style: TextStyle(fontSize: 16, height: 1.6),
                  ),
                  const SizedBox(height: 28),
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.all(24),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          const Text(
                            '따뜻한 응원 한 번',
                            style: TextStyle(
                              fontSize: 20,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          const SizedBox(height: 10),
                          Text(
                            purchase.product?.price ?? 'US\$1.00',
                            style: const TextStyle(
                              fontSize: 32,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                          const SizedBox(height: 8),
                          const Text('1달러 기준의 일회성 후원입니다.\n자동으로 정기 결제되지 않습니다.'),
                          const SizedBox(height: 20),
                          FilledButton.icon(
                            onPressed: purchase.canBuy ? purchase.buy : null,
                            icon: const Icon(Icons.favorite_outline),
                            label: Text(purchase.busy ? '결제 확인 중' : '후원하기'),
                          ),
                          const SizedBox(height: 12),
                          const Text(
                            '실제 결제 금액은 국가·통화·세금에 따라 달라질 수 있으며 Google Play 결제 창에서 확인할 수 있습니다.',
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),
                  const Text(
                    '후원은 자유롭게 선택할 수 있습니다. 후원 여부에 관계없이 모든 학습 기능을 이용할 수 있습니다.',
                  ),
                  if (purchase.loading) ...[
                    const SizedBox(height: 20),
                    const Center(child: CircularProgressIndicator()),
                  ],
                  if (purchase.message != null) ...[
                    const SizedBox(height: 20),
                    Semantics(liveRegion: true, child: Text(purchase.message!)),
                  ],
                  if (!purchase.loading)
                    TextButton(
                      onPressed: purchase.load,
                      child: const Text('Google Play 다시 확인'),
                    ),
                ],
              ),
            ),
          );
        },
      ),
    ),
  );
}
