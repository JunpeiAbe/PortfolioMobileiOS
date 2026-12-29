import Security

protocol CertificateKeychainClient: Sendable {
    func saveCertificate(_ certificate: SecCertificate, label: String) throws
    func loadCertificate(label: String) throws -> SecCertificate
    func deleteCertificate(label: String) throws
}
