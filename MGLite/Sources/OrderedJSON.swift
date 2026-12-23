import Foundation

/// 保持 key 插入顺序的 JSON 构造器。
/// Gson 序列化按字段声明顺序输出，不同接口字段顺序不同；
/// 服务端对 data 字符串重新做签名校验，因此顺序必须与原 App 一致。
struct OrderedJSON {
    private(set) var pairs: [(key: String, value: Any)] = []

    init() {}
    init(_ pairs: [(String, Any)]) { self.pairs = pairs.map { (key: $0.0, value: $0.1) } }

    mutating func set(_ key: String, _ value: Any) {
        if let i = pairs.firstIndex(where: { $0.key == key }) {
            pairs[i].value = value
        } else {
            pairs.append((key: key, value: value))
        }
    }

    func value(_ key: String) -> Any? {
        pairs.first(where: { $0.key == key })?.value
    }
}