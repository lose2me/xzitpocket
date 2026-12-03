import 'package:flutter/widgets.dart';

import '../../ui/app_components.dart';
import 'about_markdown.dart';

/// 「附加页面」：常见问题与免责声明以 Tab 呈现。
///
/// 只供阅读，不包含确认/取消等操作按钮。
class ExtraPagesPage extends StatelessWidget {
  const ExtraPagesPage({super.key});

  @override
  Widget build(BuildContext context) {
    return AppPage(
      title: '附加页面',
      child: AppPageBody(
        child: AppTabs(
          children: [
            AppTab(
              label: '常见问题',
              child: AppPageListView(
                maxWidth: AppLayout.resultMaxWidth,
                safeArea: false,
                showScrollbar: true,
                children: const [AboutMarkdown(asset: 'assets/about/faq.md')],
              ),
            ),
            AppTab(
              label: '免责声明',
              child: AppPageListView(
                maxWidth: AppLayout.resultMaxWidth,
                safeArea: false,
                showScrollbar: true,
                children: const [
                  AboutMarkdown(asset: 'assets/about/disclaimer.md'),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
