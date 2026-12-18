
import { wifiManager } from '@kit.ConnectivityKit';
import { connection } from '@kit.NetworkKit';
import { FlutterAbility, FlutterEngine, MethodCall, MethodChannel, MethodResult } from '@ohos/flutter_ohos';
import { GeneratedPluginRegistrant } from '../plugins/GeneratedPluginRegistrant';

function isIPv4Gateway(address: string): boolean {
  const parts = address.split('.');
  return parts.length === 4 && parts.every((part: string) =>
    /^(0|[1-9][0-9]{0,2})$/.test(part) && Number(part) <= 255) &&
    Number(parts[0]) > 0 && Number(parts[0]) < 224 && Number(parts[0]) !== 127;
}

async function readLink(): Promise<Map<string, Object>> {
  const link = new Map<string, Object>();
  const net = await connection.getDefaultNet();
  const capabilities = await connection.getNetCapabilities(net);
  const bearers = capabilities.bearerTypes;
  if (bearers.length === 0 || bearers.includes(connection.NetBearType.BEARER_VPN)) {
    return link;
  }
  const wifi = bearers.includes(connection.NetBearType.BEARER_WIFI);
  link.set('wifi', wifi);
  if (!wifi) {
    return link;
  }

  try {
    const info = await wifiManager.getLinkedInfo();
    if (info.connState === wifiManager.ConnState.CONNECTED) {
      if (Number.isFinite(info.rxLinkSpeed) && info.rxLinkSpeed > 0) {
        link.set('rxMbps', info.rxLinkSpeed);
      }
      // WifiLinkedInfo.linkSpeed is the uplink rate in Mbps.
      if (Number.isFinite(info.linkSpeed) && info.linkSpeed > 0) {
        link.set('txMbps', info.linkSpeed);
      }
    }
  } catch {
    // Routing information may still be available without Wi-Fi details.
  }
  try {
    const properties = await connection.getConnectionProperties(net);
    for (const route of properties.routes) {
      if (route.isDefaultRoute && route.hasGateway && isIPv4Gateway(route.gateway.address)) {
        link.set('gateway', route.gateway.address);
        break;
      }
    }
  } catch {
    // Keep the independently reported rates.
  }
  const current = await connection.getDefaultNet();
  return current.netId === net.netId ? link : new Map<string, Object>();
}

export default class EntryAbility extends FlutterAbility {
  private linkChannel: MethodChannel | null = null;

  configureFlutterEngine(flutterEngine: FlutterEngine) {
    super.configureFlutterEngine(flutterEngine);
    GeneratedPluginRegistrant.registerWith(flutterEngine);
    this.linkChannel = new MethodChannel(flutterEngine.dartExecutor, 'io.klangtix.app/ktix');
    this.linkChannel.setMethodCallHandler({
      onMethodCall: (call: MethodCall, result: MethodResult): void => {
        if (call.method !== 'readLink') {
          result.notImplemented();
          return;
        }
        readLink().then((link: Map<string, Object>) => result.success(link),
          () => result.success(new Map<string, Object>()));
      }
    });
  }

  cleanUpFlutterEngine(flutterEngine: FlutterEngine) {
    this.linkChannel?.setMethodCallHandler(null);
    this.linkChannel = null;
    super.cleanUpFlutterEngine(flutterEngine);
  }
}
