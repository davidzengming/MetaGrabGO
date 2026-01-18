//
//  ImageLoader.swift
//  MetaGrab
//
//  Created by David Zeng on 2019-08-17.
//  Copyright © 2019 David Zeng. All rights reserved.
//

import Foundation
import SwiftUI
import Combine

final class ImageLoader: ObservableObject {
    @Published private(set) var downloadedImage: UIImage?

    private var cache: ImageCache?
    private var url: URL?
    private var cancellable: AnyCancellable?
    var whereIsThisFrom: String
    private var imageHeight: CGFloat?

    init(url: String, cache: ImageCache?, whereIsThisFrom: String, loadManually: Bool = false) {
        self.url = URL(string: url)
        self.cache = cache
        self.whereIsThisFrom = whereIsThisFrom

        if !loadManually {
            self.load()
        }
    }
    
    deinit {
        cancelProcess()
    }
    
    func cancelProcess() {
        self.cancellable?.cancel()
        self.cancellable = nil
    }
    
    func load() {
        guard cancellable == nil else { return }
        guard let url = self.url else {
            #if DEBUG
            print("ImageLoader: Invalid URL")
            #endif
            return
        }

        if let image = cache?[url] {
            DispatchQueue.main.async {
                self.imageHeight = image.size.height
                self.downloadedImage = image
            }
            return
        }

        cancellable = URLSession.shared.dataTaskPublisher(for: url)
            .map { UIImage(data: $0.data) }
            .replaceError(with: nil)
            .handleEvents(receiveOutput: { [weak self] in self?.cache($0) })
            .receive(on: RunLoop.main)
            .sink(receiveCompletion: { [weak self] completion in
                switch completion {
                case .finished:
                    break
                case .failure(let error):
                    #if DEBUG
                    print("ImageLoader: received error: \(error)")
                    #endif
                }
                self?.cancelProcess()
            }, receiveValue: { [weak self] image in
                guard let self = self, let image = image else { return }
                self.imageHeight = image.size.height
                self.downloadedImage = image
            })
    }
    
    private func cache(_ image: UIImage?) {
        guard let url = url, let image = image else { return }
        cache?[url] = image
    }
}

protocol ImageCache {
    subscript(_ url: URL) -> UIImage? { get set }
}

struct TemporaryImageCache: ImageCache {
    private let cache = NSCache<NSURL, UIImage>()

    subscript(_ key: URL) -> UIImage? {
        get { cache.object(forKey: key as NSURL) }
        set {
            if let newValue = newValue {
                cache.setObject(newValue, forKey: key as NSURL)
            } else {
                cache.removeObject(forKey: key as NSURL)
            }
        }
    }
}

struct ImageCacheKey: EnvironmentKey {
    static let defaultValue: ImageCache = TemporaryImageCache()
}

extension EnvironmentValues {
    var imageCache: ImageCache {
        get { self[ImageCacheKey.self] }
        set { self[ImageCacheKey.self] = newValue }
    }
}
