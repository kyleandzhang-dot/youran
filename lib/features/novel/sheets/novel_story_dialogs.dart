part of '../novel_sheets.dart';

// ============================================================================
// 故事流程弹窗 / 转场页
// 页面入口 / 对外入口：
//   - showNovelFateRevertDialog(...)
// 其余以下划线 `_` 开头的类型/方法均为该页面内部实现或共享私有实现。
// ============================================================================

Future<void> showNovelFateRevertDialog(
  BuildContext context,
  NovelGameController controller, {
  bool previewOnly = false,
  FateRevertData? previewData,
}) async {
  final data = previewData ?? controller.fateRevert;
  await showGeneralDialog<void>(
    context: context,
    barrierDismissible: false,
    barrierLabel: '你死了',
    barrierColor: Colors.black87,
    transitionDuration: const Duration(milliseconds: 650),
    pageBuilder: (dialogContext, _, __) => PopScope(
      canPop: false,
      child: NovelDeathView(
        scoreDeduct: data.scoreDeduct,
        onContinue: () {
          Navigator.of(dialogContext).pop();
          if (!previewOnly) controller.acceptFateRevert();
        },
      ),
    ),
    transitionBuilder: (context, animation, secondaryAnimation, child) {
      final curvedAnimation = CurvedAnimation(
        parent: animation,
        curve: Curves.easeOutCubic,
      );
      return FadeTransition(
        opacity: curvedAnimation,
        child: SlideTransition(
          position: Tween<Offset>(
            begin: const Offset(0, -.035),
            end: Offset.zero,
          ).animate(curvedAnimation),
          child: child,
        ),
      );
    },
  );
}


class NovelDeathView extends StatelessWidget {
  const NovelDeathView({
    super.key,
    required this.onContinue,
    this.scoreDeduct = 0,
    this.secondary,
    this.canContinue = true,
  });

  final VoidCallback? onContinue;
  final int scoreDeduct;
  final Widget? secondary;
  final bool canContinue;

  @override
  Widget build(BuildContext context) => Material(
    color: const Color(0xFF0C0D10),
    child: SafeArea(
      child: LayoutBuilder(builder: (context, bounds) {
        final compact = bounds.maxHeight < 460;
        return Column(children: [
          Expanded(child: Center(child: SingleChildScrollView(
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              Text('你死了', style: TextStyle(
                color: Colors.white, fontSize: compact ? 26 : 32,
                fontWeight: FontWeight.w300, letterSpacing: 6,
              )),
              if (scoreDeduct > 0) ...[
                const SizedBox(height: 14),
                Text('法则损耗 −$scoreDeduct', style: const TextStyle(
                  color: Colors.white60, fontSize: 12, letterSpacing: 1,
                )),
              ],
            ]),
          ))),
          if (canContinue)
            TextButton(
              style: TextButton.styleFrom(
                foregroundColor: Colors.white,
                minimumSize: const Size(164, 50),
                textStyle: const TextStyle(fontSize: 16, letterSpacing: 3),
              ),
              onPressed: onContinue,
              child: const Text('继续睁眼'),
            ),
          if (secondary != null)
            TextButtonTheme(
              data: TextButtonThemeData(style: TextButton.styleFrom(
                foregroundColor: Colors.white60, textStyle: const TextStyle(fontSize: 12),
              )),
              child: secondary!,
            ),
          SizedBox(height: compact ? 10 : 44),
        ]);
      }),
    ),
  );
}
