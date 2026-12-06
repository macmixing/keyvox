import Foundation

/// The download URL of one file in a Hugging Face repository at one revision.
enum HuggingFaceFileURL {
    static func make(repositoryID: String, revision: String, path: String) -> URL {
        var components = URLComponents(string: "https://huggingface.co/\(repositoryID)/resolve/\(revision)/\(path)")!
        components.queryItems = [URLQueryItem(name: "download", value: "true")]
        return components.url!
    }
}
