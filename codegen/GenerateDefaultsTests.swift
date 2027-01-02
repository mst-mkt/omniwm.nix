// SPDX-License-Identifier: GPL-2.0-only
//
// Injected by codegen/generate-defaults.nu; not part of upstream.

import Foundation
import XCTest

@testable import OmniWM

final class GenerateDefaultsTests: XCTestCase {
  func testWriteDefaults() throws {
    guard let outPath = ProcessInfo.processInfo.environment["OMNIWM_DEFAULTS_OUT"] else {
      throw XCTSkip("OMNIWM_DEFAULTS_OUT is not set; defaults generation was not requested.")
    }
    let model = SettingsFileModel(export: SettingsExport.defaults())
    let encoder = JSONEncoder()
    encoder.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
    try encoder.encode(model).write(to: URL(fileURLWithPath: outPath))
  }
}
