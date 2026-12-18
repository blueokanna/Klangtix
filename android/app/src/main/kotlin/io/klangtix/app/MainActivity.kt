package io.klangtix.app

import android.content.Context
import android.net.ConnectivityManager
import android.net.NetworkCapabilities
import android.net.wifi.WifiInfo
import android.net.wifi.WifiManager
import android.os.Build
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import io.flutter.plugin.common.StandardMethodCodec
import java.net.Inet4Address

class MainActivity : FlutterActivity() {
    private var linkChannel: MethodChannel? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        val messenger = flutterEngine.dartExecutor.binaryMessenger
        val context = applicationContext
        linkChannel = MethodChannel(
            messenger, "io.klangtix.app/ktix", StandardMethodCodec.INSTANCE,
            messenger.makeBackgroundTaskQueue(),
        ).apply {
            setMethodCallHandler { call, result ->
                if (call.method == "readLink") {
                    result.success(readLink(context))
                } else {
                    result.notImplemented()
                }
            }
        }
    }

    override fun cleanUpFlutterEngine(flutterEngine: FlutterEngine) {
        linkChannel?.setMethodCallHandler(null)
        linkChannel = null
        super.cleanUpFlutterEngine(flutterEngine)
    }
}

private fun <T> queryNetwork(query: () -> T): T? = try {
    query()
} catch (_: RuntimeException) {
    // A permission may be denied or the network may disappear mid-query.
    null
}

private fun readLink(context: Context): Map<String, Any> {
    val manager = context.getSystemService(ConnectivityManager::class.java) ?: return emptyMap()
    val network = queryNetwork { manager.activeNetwork } ?: return emptyMap()
    val caps = queryNetwork { manager.getNetworkCapabilities(network) } ?: return emptyMap()
    if (caps.hasTransport(NetworkCapabilities.TRANSPORT_VPN)) return emptyMap()
    if (!caps.hasTransport(NetworkCapabilities.TRANSPORT_WIFI)) {
        val other = caps.hasTransport(NetworkCapabilities.TRANSPORT_CELLULAR) ||
            caps.hasTransport(NetworkCapabilities.TRANSPORT_ETHERNET) ||
            caps.hasTransport(NetworkCapabilities.TRANSPORT_BLUETOOTH) ||
            (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S &&
                caps.hasTransport(NetworkCapabilities.TRANSPORT_USB))
        return if (other) mapOf("wifi" to false) else emptyMap()
    }

    val link = mutableMapOf<String, Any>("wifi" to true)
    queryNetwork { manager.getLinkProperties(network) }?.routes.orEmpty().asSequence()
        .filter { it.isDefaultRoute }
        .mapNotNull { it.gateway as? Inet4Address }
        .firstOrNull {
            val first = it.address[0].toInt() and 0xff
            first in 1..223 && first != 127
        }?.hostAddress?.let { link["gateway"] = it }

    // Older releases expose only an undirected link speed.
    if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
        val info = queryNetwork {
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
                caps.transportInfo as? WifiInfo
            } else {
                @Suppress("DEPRECATION")
                context.getSystemService(WifiManager::class.java)?.connectionInfo
            }
        }
        info?.rxLinkSpeedMbps?.takeIf { it > 0 }?.let { link["rxMbps"] = it }
        info?.txLinkSpeedMbps?.takeIf { it > 0 }?.let { link["txMbps"] = it }
    }
    return if (queryNetwork { manager.activeNetwork } == network) link else emptyMap()
}
