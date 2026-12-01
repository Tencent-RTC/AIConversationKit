// Copyright (c) 2026 Tencent. All rights reserved.
// Module:   GenerateTestUserSig
//
// Description: 在本地计算 UserSig。UserSig 是腾讯云设计的安全签名，由 SDKAppID、UserID、
// EXPIRETIME 经 HMAC-SHA256 计算得出。
//
// 注意：仅用于本地调试跑通 Demo，不要用于正式上线的应用。
//   客户端代码中的密钥很容易被逆向获取，密钥泄露后攻击者可以盗用你的云流量。
//   正式环境应把 UserSig 的计算放到业务服务端，App 需要时向服务端请求。
//   参考 https://cloud.tencent.com/document/product/647/17275

import Compression
import CryptoKit
import Foundation
import os.log

enum GenerateTestUserSig {

    private static let log = OSLog(subsystem: "com.tencent.trtc.aiconversation.app",
                                   category: "GenerateTestUserSig")

    /// 签名有效期，单位秒，默认 604800（7 天），不建议设置过短。
    private static let expireTime = 604_800

    /// SDKAppID 与密钥是否可用。
    static func isConfigured(sdkAppId: Int, secretKey: String) -> Bool {
        sdkAppId > 0 && !secretKey.isEmpty
    }

    /// 计算 UserSig。凭证不合法时返回空字符串。
    static func genTestUserSig(sdkAppId: Int, secretKey: String, userId: String) -> String {
        guard isConfigured(sdkAppId: sdkAppId, secretKey: secretKey) else {
            os_log("invalid sdkAppId or secretKey", log: log, type: .error)
            return ""
        }
        guard !userId.isEmpty else {
            os_log("userId is empty", log: log, type: .error)
            return ""
        }
        return genTLSSignature(sdkAppId: sdkAppId, userId: userId, expire: expireTime, secretKey: secretKey)
    }

    private static func genTLSSignature(sdkAppId: Int, userId: String, expire: Int,
                                        secretKey: String) -> String {
        let currTime = Int(Date().timeIntervalSince1970)
        let contentToBeSigned = "TLS.identifier:\(userId)\n"
            + "TLS.sdkappid:\(sdkAppId)\n"
            + "TLS.time:\(currTime)\n"
            + "TLS.expire:\(expire)\n"

        let key = SymmetricKey(data: Data(secretKey.utf8))
        let mac = HMAC<SHA256>.authenticationCode(for: Data(contentToBeSigned.utf8), using: key)
        let sig = Data(mac).base64EncodedString()

        let sigDoc: [String: Any] = [
            "TLS.ver": "2.0",
            "TLS.identifier": userId,
            "TLS.sdkappid": sdkAppId,
            "TLS.expire": expire,
            "TLS.time": currTime,
            "TLS.sig": sig,
        ]
        guard let json = try? JSONSerialization.data(withJSONObject: sigDoc),
              let compressed = zlibCompress(json)
        else {
            os_log("failed to build TLS signature", log: log, type: .error)
            return ""
        }
        return base64EncodeUrl(compressed)
    }

    /// zlib 格式压缩（RFC 1950：2 字节头 + raw DEFLATE + Adler-32），与 Java Deflater 默认输出一致。
    /// Compression 框架的 COMPRESSION_ZLIB 只产出 raw DEFLATE，这里补上头和校验和。
    private static func zlibCompress(_ input: Data) -> Data? {
        let capacity = max(input.count * 2, 1024)
        var buffer = [UInt8](repeating: 0, count: capacity)
        let written = input.withUnsafeBytes { (src: UnsafeRawBufferPointer) -> Int in
            guard let base = src.bindMemory(to: UInt8.self).baseAddress else { return 0 }
            return compression_encode_buffer(&buffer, capacity, base, input.count, nil, COMPRESSION_ZLIB)
        }
        guard written > 0 else { return nil }

        var output = Data([0x78, 0x9C])
        output.append(contentsOf: buffer[0..<written])
        let checksum = adler32(input)
        output.append(contentsOf: [
            UInt8((checksum >> 24) & 0xFF), UInt8((checksum >> 16) & 0xFF),
            UInt8((checksum >> 8) & 0xFF), UInt8(checksum & 0xFF),
        ])
        return output
    }

    private static func adler32(_ data: Data) -> UInt32 {
        let mod: UInt32 = 65_521
        var a: UInt32 = 1
        var b: UInt32 = 0
        for byte in data {
            a = (a + UInt32(byte)) % mod
            b = (b + a) % mod
        }
        return (b << 16) | a
    }

    /// base64 后的 '+' '/' '=' 需替换为 '*' '-' '_'，否则无法作为 URL 参数传递。
    private static func base64EncodeUrl(_ input: Data) -> String {
        input.base64EncodedString()
            .replacingOccurrences(of: "+", with: "*")
            .replacingOccurrences(of: "/", with: "-")
            .replacingOccurrences(of: "=", with: "_")
    }
}
