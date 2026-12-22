import SwiftUI
import VisionKit

enum CampusScanRoute: Hashable {
    case washer(String), water(String), seat(String), waybill(String)

    static func detect(_ raw: String) -> Self? {
        let code = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if SeatCheckIn.isSeatCode(code) { return .seat(code) }
        if let number = ExpressWaybill.normalized(code),
           number.range(of: #"^(SF|JD|JDX|JT|YT|ZTO|STO|YTO|EMS)?[0-9]{10,18}$"#,
                        options: .regularExpression) != nil {
            return .waybill(number)
        }
        guard let url = URLComponents(string: code),
              url.scheme?.lowercased() == "https", url.host?.lowercased() == "q.ujing.com.cn",
              url.port == nil || url.port == 443, url.user == nil, url.password == nil,
              url.fragment == nil, let items = url.queryItems,
              items.filter({ $0.name == "cd" }).count == 1,
              let id = items.first(where: { $0.name == "cd" })?.value,
              !id.isEmpty, !id.allSatisfy({ $0 == "0" }) else { return nil }
        switch url.path {
        case "/ucqrc/index.html": return .washer(code)
        case "/water/index.html": return .water(code)
        default: return nil
        }
    }
}

private struct ScannedWaybillView: View {
    let number: String
    @State private var model = ExpressModel()

    var body: some View {
        ExpressTrackingView(state: model, initialWaybill: number)
    }
}

struct ScannerView: View {
    @Environment(\.dismiss) private var dismiss
    @State private var scanned: String?
    @State private var delivered = false

    @State private var route: CampusScanRoute?

    /// 业务页自行处理扫码结果，首页自动分流。
    var onScanned: ((String) -> Void)?

    init(onScanned: ((String) -> Void)? = nil) {
        self.onScanned = onScanned
    }

    private var isSupported: Bool {
        DataScannerViewController.isSupported && DataScannerViewController.isAvailable
    }

    var body: some View {
        if onScanned != nil {
            NavigationStack { camera }
        } else {
            camera.navigationDestination(item: $route) { target in
                switch target {
                case .washer(let code): UJingServiceView(destination: .washer, scannedCode: code)
                case .water(let code): UJingServiceView(destination: .water, scannedCode: code)
                case .seat(let code): MyReservesView(scannedCode: code)
                case .waybill(let number): ScannedWaybillView(number: number)
                }
            }
        }
    }

    private var camera: some View {
        Group {
            if route != nil || scanned != nil {
                Color.clear
            } else if isSupported {
                DataScannerRepresentable(onScan: handleScan)
                    .ignoresSafeArea(edges: .bottom)
                    .overlay {
                        Image(systemName: "viewfinder")
                            .resizable().scaledToFit()
                            .fontWeight(.ultraLight)
                            .foregroundStyle(.white.opacity(0.85))
                            .shadow(radius: 4)
                            .frame(maxWidth: 255, maxHeight: 255)
                            .allowsHitTesting(false).accessibilityHidden(true)
                    }
                    .overlay(alignment: .bottom) {
                        Text("对准二维码或条形码")
                            .font(.footnote)
                            .padding(.horizontal, 12)
                            .padding(.vertical, 8)
                            .background(.thinMaterial, in: Capsule())
                            .padding(.bottom, 24)
                    }
            } else {
                ContentUnavailableView(
                    "当前设备不支持扫码",
                    systemImage: "camera.viewfinder",
                    description: Text("模拟器或没有可用相机的设备无法扫码，请在真机上使用。")
                )
            }
        }
        .navigationTitle("扫一扫")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .cancellationAction) {
                if onScanned != nil { Button("关闭") { dismiss() } }
            }
        }
        .alert("扫到内容", isPresented: Binding(
            get: { scanned != nil },
            set: { if !$0 { scanned = nil } }
        ), presenting: scanned) { code in
            if let number = ExpressWaybill.normalized(code) {
                Button("快递单号") { route = .waybill(number) }
                if case .success = WaterQRCode.parse(code) {
                    Button("饮水机") { route = .water(code) }
                }
            }
            Button("复制") { UIPasteboard.general.string = code }
            Button("关闭", role: .cancel) {}
        } message: { code in
            Text(code)
        }
    }

    private func handleScan(_ code: String) {
        guard !delivered, route == nil, scanned == nil else { return }
        UINotificationFeedbackGenerator().notificationOccurred(.success)
        if let onScanned {
            delivered = true
            onScanned(code)
            dismiss()
        } else {
            if let target = CampusScanRoute.detect(code) { route = target }
            else { scanned = code }
        }
    }
}

// MARK: - 控制器包装

private struct DataScannerRepresentable: UIViewControllerRepresentable {
    let onScan: (String) -> Void

    func makeUIViewController(context: Context) -> DataScannerViewController {
        let controller = DataScannerViewController(
            recognizedDataTypes: [.barcode(symbologies: [.qr, .code128, .ean13, .code39])],
            qualityLevel: .balanced,
            recognizesMultipleItems: false,
            isHighFrameRateTrackingEnabled: false,
            isHighlightingEnabled: true
        )
        controller.delegate = context.coordinator
        return controller
    }

    func updateUIViewController(_ controller: DataScannerViewController, context: Context) {
        try? controller.startScanning()
    }

    static func dismantleUIViewController(_ controller: DataScannerViewController, coordinator: Coordinator) {
        controller.stopScanning()
        controller.delegate = nil
    }

    func makeCoordinator() -> Coordinator {
        Coordinator(onScan: onScan)
    }

    final class Coordinator: NSObject, DataScannerViewControllerDelegate {
        private let onScan: (String) -> Void

        init(onScan: @escaping (String) -> Void) {
            self.onScan = onScan
        }

        func dataScanner(
            _ dataScanner: DataScannerViewController,
            didAdd addedItems: [RecognizedItem],
            allItems: [RecognizedItem]
        ) {
            for item in addedItems {
                if case .barcode(let barcode) = item,
                   let payload = barcode.payloadStringValue {
                    onScan(payload)
                }
            }
        }
    }
}
