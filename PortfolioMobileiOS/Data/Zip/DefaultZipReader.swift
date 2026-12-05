import Foundation

struct DefaultZipReader {
    var data: Data
    private(set) var entries: [Entry] = []
    
    
    init(data: Data) throws {
        self.data = data
    }
    
    func contents(of entry: Entry) throws -> Data {
        return Data()
    }
}
