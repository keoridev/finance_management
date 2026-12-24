import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../services/ai_roast_service.dart';
import '../state/finance_controller.dart';
import '../theme/app_colors.dart';
import '../theme/app_theme.dart';
import '../widgets/capybara.dart';
import '../widgets/glass_container.dart';
import '../widgets/surface_list.dart';

class AIRoastScreen extends StatefulWidget {
  final FinanceController controller;

  const AIRoastScreen({super.key, required this.controller});

  @override
  State<AIRoastScreen> createState() => _AIRoastScreenState();
}

class _AIRoastScreenState extends State<AIRoastScreen> {
  AIRoastResult? _roast;
  bool _isLoading = false;
  final TextEditingController _apiKeyController = TextEditingController();

  @override
  void initState() {
    super.initState();
    _loadApiKey();
    _generateRoast();
  }

  Future<void> _loadApiKey() async {
    final key = await AIRoastService.getApiKey();
    if (key != null && mounted) _apiKeyController.text = key;
  }

  Future<void> _generateRoast() async {
    setState(() => _isLoading = true);
    final goals = widget.controller.savingsGoals;
    final result = await AIRoastService.generateRoast(
      transactions: widget.controller.transactions,
      totalBalance: widget.controller.totalBalance,
      streak: widget.controller.noSpendStreak,
      dreamGoal: goals.isEmpty
          ? FinanceController.noGoalTitle
          : goals.first.title,
      remainingGoal: goals.isEmpty
          ? 0
          : goals.first.targetAmount - goals.first.currentAmount,
    );
    if (!mounted) return;
    setState(() {
      _roast = result;
      _isLoading = false;
    });
  }

  @override
  void dispose() {
    _apiKeyController.dispose();
    super.dispose();
  }

  void _showApiKey() {
    SheetFrame.show(
      context,
      title: 'Ключ Gemini',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Text(
            'С ключом разбор пишет Gemini: туда уйдут баланс, цель и до 15 '
            'операций за неделю. Без ключа приложение составит его само, '
            'ничего не отправляя.',
            style: TextStyle(
              fontSize: 14,
              height: 1.4,
              color: AppColors.textSecondary,
            ),
          ),
          const SizedBox(height: 14),
          TextField(
            controller: _apiKeyController,
            decoration: const InputDecoration(hintText: 'AIzaSy…'),
          ),
          const SizedBox(height: 14),
          ElevatedButton(
            onPressed: () async {
              final navigator = Navigator.of(context);
              await AIRoastService.saveApiKey(_apiKeyController.text);
              navigator.pop();
              if (mounted) _generateRoast();
            },
            child: const Text('Сохранить ключ'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final roast = _roast;
    return GlassBackgroundScaffold(
      appBar: AppBar(
        title: const Text('Прожарка трат'),
        actions: [
          IconButton(
            icon: const Icon(Icons.key_rounded, size: 20),
            tooltip: 'Ключ Gemini',
            onPressed: _showApiKey,
          ),
          const SizedBox(width: 6),
        ],
      ),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 580),
          child: ListView(
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 40),
            children: [
              Align(
                alignment: Alignment.centerLeft,
                child: Capybara(
                  size: 132,
                  face: roast == null || roast.toxicityScore < 50
                      ? CapybaraFace.calm
                      : CapybaraFace.surprised,
                ),
              ),
              const SizedBox(height: 8),
              if (_isLoading || roast == null)
                const Text(
                  'Считаю траты за неделю…',
                  style: TextStyle(
                    fontSize: 16,
                    color: AppColors.textSecondary,
                  ),
                )
              else ...[
                Text(
                  roast.verdict,
                  style: const TextStyle(
                    fontFamily: AppTheme.displayFont,
                    fontSize: 24,
                    height: 1.2,
                    fontWeight: FontWeight.w700,
                    letterSpacing: -0.8,
                    color: AppColors.primary,
                  ),
                ),
                const SizedBox(height: 14),
                Text(
                  roast.roastText,
                  style: const TextStyle(
                    fontSize: 17,
                    height: 1.5,
                    color: Colors.white,
                  ),
                ),
                const SizedBox(height: 14),
                Text(
                  roast.isFromApi
                      ? 'Написал Gemini по операциям за неделю'
                      : 'Составлено на телефоне по операциям за неделю',
                  style: const TextStyle(
                    fontSize: 13,
                    color: AppColors.textSecondary,
                  ),
                ),
                const SizedBox(height: 26),
                ElevatedButton(
                  onPressed: () {
                    HapticFeedback.lightImpact();
                    Clipboard.setData(ClipboardData(text: roast.roastText));
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(content: Text('Скопировано')),
                    );
                  },
                  child: const Text('Скопировать'),
                ),
                if (roast.isFromApi)
                  TextButton(
                    onPressed: _generateRoast,
                    child: const Text('Написать другой вариант'),
                  ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
