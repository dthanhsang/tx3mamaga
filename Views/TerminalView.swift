import SwiftUI

struct TerminalView: View {
    @ObservedObject var adb: ADBManager
    @State private var command = "getprop ro.product.model"
    @State private var output = ""
    @State private var running = false

    var body: some View {
        VStack(spacing: 12) {
            ScrollView {
                Text(output.isEmpty ? "Kết quả lệnh sẽ hiển thị tại đây." : output)
                    .font(.system(.footnote, design: .monospaced))
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .textSelection(.enabled).padding()
            }.background(.black.opacity(0.25))
            HStack {
                TextField("Nhập lệnh Android shell", text: $command, axis: .vertical)
                    .textFieldStyle(.roundedBorder)
                Button { Task { await execute() } } label: { Image(systemName: "paperplane.fill") }
                    .disabled(running || command.trimmingCharacters(in: .whitespaces).isEmpty)
            }.padding(.horizontal)
        }.navigationTitle("ADB Terminal")
    }

    private func execute() async {
        running = true
        defer { running = false }
        output += "\n$ \(command)\n"
        do { output += try await adb.run(command) }
        catch { output += "\nERROR: \(error.localizedDescription)\n" }
    }
}
