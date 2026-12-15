// Copyright (c) 2026 The swift-multiarray authors. All rights reserved.
//
// Licensed under the Apache License, Version 2.0 (the "License");
// you may not use this file except in compliance with the License.
// You may obtain a copy of the License at
//
//     http://www.apache.org/licenses/LICENSE-2.0
//
// Unless required by applicable law or agreed to in writing, software
// distributed under the License is distributed on an "AS IS" BASIS,
// WITHOUT WARRANTIES OR CONDITIONS OF ANY KIND, either express or implied.
// See the License for the specific language governing permissions and
// limitations under the License.

extension MultiArray: Decodable where Element: Decodable {
    private enum CodingKeys: CodingKey {
        case version
        case count
        case values
    }

    public init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)

        // Version 2.0.0 did not write a version field. Its format is version 1.
        let version = try container.decodeIfPresent(Int.self, forKey: .version) ?? 1
        guard version == 1 else {
            throw DecodingError.dataCorruptedError(
                forKey: .version, in: container, debugDescription: "Unsupported MultiArray coding version: \(version)"
            )
        }

        let count = try container.decode(Int.self, forKey: .count)
        guard count >= 0 else {
            throw DecodingError.dataCorruptedError(
                forKey: .count, in: container, debugDescription: "MultiArray count must be non-negative"
            )
        }

        var values = try container.nestedUnkeyedContainer(forKey: .values)
        self = try .init(count: count) { _ in try values.decode(Element.self) }
        guard values.isAtEnd else {
            throw DecodingError.dataCorruptedError(
                in: values, debugDescription: "More values than expected for count: \(count)"
            )
        }
    }
}
