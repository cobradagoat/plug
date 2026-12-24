import SwiftUI
import UIKit

struct LockScreenMockView: View {
    let digits: [Data]
    @Environment(\.dismiss) private var dismiss

    private let columns = Array(repeating: GridItem(.flexible(), spacing: 18), count: 3)

    private var keys: [String] {
        ["1", "2", "3", "4", "5", "6", "7", "8", "9", "", "0", "⌫"]
    }

    var body: some View {
        NavigationStack {
            ZStack {
                LinearGradient(colors: [Color(hex: 0x0B1220), Color(hex: 0x1E1B4B), Color(hex: 0x0A84FF).opacity(0.5)],
                               startPoint: .top, endPoint: .bottom)
                    .ignoresSafeArea()
                VStack(spacing: 18) {
                    VStack(spacing: 2) {
                        Text(Date(), style: .time)
                            .font(.system(size: 64, weight: .bold, design: .rounded))
                            .foregroundStyle(.white)
                        Text(Date(), style: .date)
                            .font(.system(size: 15, weight: .medium))
                            .foregroundStyle(.white.opacity(0.75))
                    }
                    .padding(.top, 24)

                    LazyVGrid(columns: columns, spacing: 16) {
                        ForEach(Array(keys.enumerated()), id: \.offset) { _, key in
                            if key.isEmpty {
                                Color.clear.frame(width: 76, height: 76)
                            } else if key == "⌫" {
                                Image(systemName: "delete.left.fill")
                                    .font(.system(size: 22, weight: .semibold))
                                    .foregroundStyle(.white)
                                    .frame(width: 76, height: 76)
                            } else if let idx = Int(key), idx < digits.count, let img = UIImage(data: digits[idx]) {
                                Image(uiImage: img)
                                    .resizable()
                                    .scaledToFit()
                                    .frame(width: 76, height: 76)
                            } else {
                                Circle().fill(Color.white.opacity(0.18))
                                    .frame(width: 76, height: 76)
                                    .overlay(Text(key).font(.system(size: 32, weight: .medium)).foregroundStyle(.white))
                            }
                        }
                    }
                    .padding(.horizontal, 34)
                    Spacer()
                    Text("Passcode")
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(.white.opacity(0.75))
                        .padding(.bottom, 12)
                }
            }
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) { Button("Done") { dismiss() } }
            }
            .navigationTitle("Lock Screen Preview")
            .navigationBarTitleDisplayMode(.inline)
        }
    }
}
