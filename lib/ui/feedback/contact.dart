import '../../data/feedback.dart';
import '../kit.dart';
import 'form.dart';
import 'history.dart';

class ContactPage extends StatelessWidget {
  const ContactPage({super.key, this.embedded = false});
  final bool embedded;

  // Public links from CommunicationScreen at the pinned Android revision.
  static const _group =
      'https://qun.qq.com/universal-share/share?ac=1&authKey=ovypS7JPJ4dfnh%2FKgN0jtJk%2BdsVhcQvjZEt67oApCjmwUooXefmJUW%2BP1B50bd%2B%2F&busi_data=eyJncm91cENvZGUiOiIxMDAxNTUxNzQxIiwidG9rZW4iOiJWbHd2N1VvMXVObzhpcUtiRUdVZVVwVksxcE5pR0NjMTdiTW45emdONk10dEFZQ2dqc25uMGRkQ2ttMG5NdWx0IiwidWluIjoiNDM5MDg5NzAzIn0%3D&data=6fyq_pHS0i9AI0qTMHv9Xh2HWoCh1RTT12wL1vk29GnjXUR_B1MYN7rISppz9HIZ1nOaDhF-QBkU9Wc4Vypstw&svctype=4&tempid=h5_group_info';
  static const _channel = 'https://pd.qq.com/s/g4n2qm2sx?b=9';
  static const _issues = 'https://github.com/lose2me/xzitpocket/issues';

  @override
  Widget build(BuildContext context) {
    Future<void> visit(String link) async {
      if (!await context.read.device.openLink(Uri.parse(link)) &&
          context.mounted) {
        context.toast('无法打开链接');
      }
    }

    FeedbackClient client() => FeedbackClient(context.read.session);
    Widget row(String name, String subtitle, VoidCallback tap) =>
        NexioTile(context.tr(name), subtitle: context.tr(subtitle), onTap: tap);
    return PageShell(
      '问题反馈',
      embedded: embedded,
      children: [
        NexioSection(context.tr('联系我们'), top: 8),
        NexioCard(
          children: [
            row('加入交流群', '加入QQ群与其他用户交流', () => visit(_group)),
            row('加入频道', '加入QQ频道与其他用户交流', () => visit(_channel)),
          ],
        ),
        NexioSection(context.tr('反馈与建议')),
        NexioCard(
          children: [
            row('前往GitHub反馈', '在GitHub Issues提交反馈和建议', () => visit(_issues)),
            row(
              '应用内反馈',
              '在应用内提交 Bug 报告或功能建议',
              () => context.push(FeedbackForm(client: client())),
            ),
          ],
        ),
        NexioSection(context.tr('开发进度')),
        NexioCard(
          children: [
            row(
              '查看开发进度',
              '新功能开发与问题修复的进展',
              () => context.push(
                FeedbackHistory(client: client(), roadmap: true),
              ),
            ),
          ],
        ),
      ],
    );
  }
}
