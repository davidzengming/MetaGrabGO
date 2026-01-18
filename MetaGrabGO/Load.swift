//
//  Load.swift
//  MetaGrab
//
//  Created by David Zeng on 2019-08-17.
//  Copyright © 2019 David Zeng. All rights reserved.
//

import Foundation

enum JSONLoadError: LocalizedError {
    case decodingFailed(type: String, underlyingError: Error)

    var errorDescription: String? {
        switch self {
        case .decodingFailed(let type, let error):
            return "Failed to decode JSON as \(type): \(error.localizedDescription)"
        }
    }
}

func load<T: Decodable>(jsonData: Data, as type: T.Type = T.self) throws -> T {
    let decoder = JSONDecoder()
    decoder.keyDecodingStrategy = .convertFromSnakeCase
    let dateFormat = DateFormatter()
    dateFormat.locale = Locale(identifier: "en_US_POSIX")
    dateFormat.dateFormat = "yyyy-MM-dd'T'HH:mm:ss"
    decoder.dateDecodingStrategy = .formatted(dateFormat)

    do {
        return try decoder.decode(T.self, from: jsonData)
    } catch {
        throw JSONLoadError.decodingFailed(type: String(describing: T.self), underlyingError: error)
    }
}
