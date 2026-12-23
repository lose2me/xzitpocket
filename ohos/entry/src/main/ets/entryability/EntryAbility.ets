import { FlutterAbility, FlutterEngine, MethodChannel } from '@ohos/flutter_ohos';
import { AbilityConstant, Want } from '@kit.AbilityKit';
import { GeneratedPluginRegistrant } from '../plugins/GeneratedPluginRegistrant';
import { DeviceBridge } from './DeviceBridge';

function target(want: Want): string | undefined {
  const page = want.parameters?.['target'];
  if (typeof page !== 'string') return undefined;
  if (page === 'today' || page === 'tomorrow' || page === 'week') return page;
  return /^(week|day)\/[0-9]{4}-[0-9]{2}-[0-9]{2}$/.test(page) ? page : undefined;
}

export default class EntryAbility extends FlutterAbility {
  private bridge?: DeviceBridge;
  private initial?: string;

  onCreate(want: Want, launch: AbilityConstant.LaunchParam): void {
    this.initial = target(want);
    super.onCreate(want, launch);
  }

  onNewWant(want: Want, launch: AbilityConstant.LaunchParam): void {
    super.onNewWant(want, launch);
    const page = target(want);
    if (page !== undefined) {
      if (this.bridge) this.bridge.openPage(page);
      else this.initial = page;
    }
  }

  configureFlutterEngine(engine: FlutterEngine): void {
    super.configureFlutterEngine(engine);
    GeneratedPluginRegistrant.registerWith(engine);
    const channel = new MethodChannel(engine.dartExecutor, 'live.xuda.xzitpocket/device');
    this.bridge = new DeviceBridge(this.context, channel, this.initial);
    channel.setMethodCallHandler(this.bridge);
  }

  onDestroy(): void {
    this.bridge?.close();
    super.onDestroy();
  }
}

