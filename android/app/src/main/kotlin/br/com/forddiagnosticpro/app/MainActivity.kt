package br.com.forddiagnosticpro.app

import android.Manifest
import android.bluetooth.BluetoothAdapter
import android.bluetooth.BluetoothDevice
import android.bluetooth.BluetoothManager
import android.bluetooth.BluetoothSocket
import android.content.Context
import android.content.pm.PackageManager
import android.os.Build
import android.view.WindowManager
import androidx.core.app.ActivityCompat
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.util.UUID
import java.io.IOException
import java.util.concurrent.Executors

class MainActivity : FlutterActivity() {
    private val executor = Executors.newSingleThreadExecutor()
    private var socket: BluetoothSocket? = null
    private val uuid = UUID.fromString("00001101-0000-1000-8000-00805F9B34FB")
    private val channelName = "ford_diagnostic/obd"
    private val requestCode = 2001
    private data class PendingPermissionCall(
        val method: String,
        val args: Map<*, *>?,
        val result: MethodChannel.Result
    )
    private val pendingPermissionCalls = mutableListOf<PendingPermissionCall>()
    private var permissionRequestInFlight = false

    private fun adapter(): BluetoothAdapter? =
        (getSystemService(Context.BLUETOOTH_SERVICE) as BluetoothManager).adapter

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, channelName).setMethodCallHandler { call, result ->
            val args = call.arguments as? Map<*, *>
            if (Build.VERSION.SDK_INT >= 31 &&
                ActivityCompat.checkSelfPermission(this, Manifest.permission.BLUETOOTH_CONNECT) != PackageManager.PERMISSION_GRANTED) {
                pendingPermissionCalls.add(PendingPermissionCall(call.method, args, result))
                if (!permissionRequestInFlight) {
                    permissionRequestInFlight = true
                    try {
                        ActivityCompat.requestPermissions(this, arrayOf(Manifest.permission.BLUETOOTH_CONNECT), requestCode)
                    } catch (e: Exception) {
                        permissionRequestInFlight = false
                        val queued = pendingPermissionCalls.toList()
                        pendingPermissionCalls.clear()
                        queued.forEach {
                            it.result.error("PERMISSION", e.message ?: "Não foi possível solicitar permissão Bluetooth", null)
                        }
                    }
                }
            } else execute(call.method, args, result)
        }
    }

    override fun onRequestPermissionsResult(requestCode: Int, permissions: Array<out String>, grantResults: IntArray) {
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)
        if (requestCode == this.requestCode) {
            permissionRequestInFlight = false
            val granted = grantResults.isNotEmpty() &&
                grantResults[0] == PackageManager.PERMISSION_GRANTED
            val queued = pendingPermissionCalls.toList()
            pendingPermissionCalls.clear()
            queued.forEach { pendingCall ->
                if (granted) execute(pendingCall.method, pendingCall.args, pendingCall.result)
                else pendingCall.result.error("PERMISSION", "Permissão Bluetooth negada", null)
            }
        }
    }

    private fun execute(method: String, args: Map<*, *>?, result: MethodChannel.Result) {
        executor.execute {
            try {
                val value: Any? = when (method) {
                    "paired" -> adapter()?.bondedDevices?.map { mapOf("name" to (it.name ?: "Bluetooth"), "address" to it.address) } ?: emptyList<Map<String, String>>()
                    "connect" -> {
                        val address = args?.get("address") as? String ?: error("Endereço ausente")
                        val previous = socket
                        socket = null
                        try { previous?.close() } catch (_: Exception) {}
                        runOnUiThread { window.clearFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON) }
                        val device = adapter()?.getRemoteDevice(address) ?: error("Bluetooth indisponível")
                        // Sem varredura: conexao com dispositivo ja pareado.
                        // connect() nao tem timeout proprio: roda em thread separada
                        // e fecha o socket se passar de 10s, desbloqueando a chamada.
                        val candidate = device.createRfcommSocketToServiceRecord(uuid)
                        var failure: Exception? = null
                        try {
                            val connector = Thread {
                                try { candidate.connect() } catch (e: Exception) { failure = e }
                            }
                            connector.start()
                            connector.join(10_000)
                            if (connector.isAlive) {
                                try { candidate.close() } catch (_: Exception) {}
                                connector.join(2_000)
                                throw IOException("Tempo esgotado ao conectar ao ELM327 pareado")
                            }
                            if (failure != null) {
                                throw IOException("Falha ao conectar ao ELM327 pareado: ${failure!!.message}")
                            }
                            socket = candidate
                        } catch (e: Exception) {
                            try { candidate.close() } catch (_: Exception) {}
                            throw e
                        }
                        runOnUiThread { window.addFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON) }
                        null
                    }
                    "disconnect" -> {
                        socket?.close(); socket = null
                        runOnUiThread { window.clearFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON) }
                        null
                    }
                    "command" -> {
                        val command = args?.get("command") as? String ?: error("Comando ausente")
                        // Allowlist: AT basicos, enderecamento CAN, consultas OBD
                        // e consultas UDS de leitura (19/22). A unica excecao
                        // de escrita e 14FFFFFF, usada exclusivamente pelo botao
                        // de limpeza forcada, apos as validacoes e confirmacao
                        // realizadas no fluxo Flutter. Nenhuma outra escrita UDS.
                        require(Regex("^(ATZ|ATE0|ATL0|ATS0|ATH0|ATSP0|ATI|ATDP|AT SH [0-9A-F]{3}|AT CRA [0-9A-F]{3}|AT AR|01[0-9A-F]{2}|02[0-9A-F]{4}|03|04|07|0A|0900|0902|1902FF|22[0-9A-F]{4}|14FFFFFF|1001|1003|3E00)$").matches(command)) { "Comando não permitido" }
                        send(command)
                    }
                    else -> error("Método desconhecido: $method")
                }
                runOnUiThread { result.success(value) }
            } catch (e: Exception) {
                runOnUiThread { result.error("OBD_ERROR", e.message ?: "Erro de conexão", null) }
            }
        }
    }

    private fun send(command: String): String {
        val s = socket ?: error("ELM327 desconectado")
        try {
            val input = s.inputStream
            val output = s.outputStream
            while (input.available() > 0) input.read()
            output.write("$command\r".toByteArray(Charsets.US_ASCII))
            output.flush()
            val sb = StringBuilder()
            val deadline = System.currentTimeMillis() + 6500
            while (System.currentTimeMillis() < deadline) {
                if (input.available() > 0) {
                    val c = input.read()
                    if (c < 0) throw IOException("Conexão encerrada")
                    if (c.toChar() == '>') return sb.toString()
                    sb.append(c.toChar())
                    if (sb.length > 8192) throw IOException("Resposta muito longa")
                } else Thread.sleep(20)
            }
            throw IOException("Tempo esgotado aguardando ELM327: $command")
        } catch (e: Exception) {
            // Uma falha depois do inicio da leitura pode deixar bytes atrasados
            // no buffer. Invalida a sessao para impedir que contaminem o proximo
            // comando; o usuario precisara reconectar o adaptador.
            try { s.close() } catch (_: Exception) {}
            if (socket === s) socket = null
            runOnUiThread { window.clearFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON) }
            if (e is InterruptedException) Thread.currentThread().interrupt()
            throw e
        }
    }
    override fun onDestroy() {
        permissionRequestInFlight = false
        val queued = pendingPermissionCalls.toList()
        pendingPermissionCalls.clear()
        queued.forEach {
            it.result.error("ACTIVITY_DESTROYED", "Atividade encerrada antes da conclusão da permissão Bluetooth", null)
        }
        val activeSocket = socket
        socket = null
        try { activeSocket?.close() } catch (_: Exception) {}
        window.clearFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
        executor.shutdownNow()
        super.onDestroy()
    }
}
