// swift-tools-version: 6.2
// A module of its own because llama.cpp and whisper.cpp ship different ggml headers, which one module cannot import.
import PackageDescription

let package = Package(
    name: "GemmaTranslator",
    platforms: [.macOS("15.4")],
    products: [.library(name: "GemmaTranslator", targets: ["GemmaTranslator"])],
    dependencies: [.package(url: "https://github.com/mattt/llama.swift", exact: "3.0.0")],
    targets: [
        .target(name: "GemmaTranslator", dependencies: [.product(name: "LlamaSwift", package: "llama.swift")]),
    ]
)
