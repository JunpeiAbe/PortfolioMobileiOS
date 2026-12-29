import Foundation
import Network
import Security

/// 端末間通信で使用する通信プロトコルの設定
enum PeerTransport {
    /// メッセージの送受信形式
    typealias MessageCoder = Coder<
        PeerMessage, // 送信する型
        PeerMessage, // 受信する型
        NetworkJSONCoder // エンコード・デコード形式
    >
    /// 端末間の接続
    typealias Connection = NetworkConnection<MessageCoder>
    /// 接続の待ち受け
    typealias Listener = NetworkListener<MessageCoder>
    
    /// 通信パラメータを生成する
    static func parameters(
        identity: sec_identity_t,
        verifyPeer: @escaping @Sendable (SecTrust) -> Bool
    ) -> NWParametersBuilder<MessageCoder> {
        .parameters {
            // 通信プロトコルの階層を構築
            Coder(PeerMessage.self, using: .json) { // 送信データをJSONに変換
                TLS { // TLSで暗号化
                    TCP() // TCPで送信する
                }
                .peerAuthentication(.required) // 接続相手の認証を必須にする
                .localIdentity(identity) // 自端末の証明書と秘密鍵を設定する
                .certificateValidator { _, trust in // 接続相手の証明書を検証する
                    verifyPeer(
                        sec_trust_copy_ref(trust)
                            .takeRetainedValue()
                    )
                }
            }
        }
    }
    
    /// QRコード表示側の通信パラメータを生成する。
    static func listenerParameters(
        identity: sec_identity_t
    ) -> NWParametersBuilder<MessageCoder> {
        let tls = TLS {
            TCP()
        }
            .localIdentity(identity)
            .peerAuthentication(.none)
        
        return parameters(tls: tls)
    }
    
    /// カメラ側の通信パラメータを生成する。
    static func connectionParameters(
        verifyServer: @escaping @Sendable (SecTrust) -> Bool
    ) -> NWParametersBuilder<MessageCoder> {
        let tls = TLS {
            TCP()
        }
            .peerAuthentication(.required)
            .certificateValidator { _, trust in
                let secTrust = sec_trust_copy_ref(trust)
                    .takeRetainedValue()
                
                return verifyServer(secTrust)
            }
        
        return parameters(tls: tls)
    }
    
    /// 共通の通信パラメータを生成する。
    private static func parameters(
        tls: TLS
    ) -> NWParametersBuilder<MessageCoder> {
        .parameters {
            Coder(PeerMessage.self, using: .json) {
                tls
            }
        }
    }
}
