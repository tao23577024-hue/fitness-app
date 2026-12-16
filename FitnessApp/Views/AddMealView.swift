import SwiftUI
import PhotosUI
import UIKit

/// 记餐：手动 / 食物库按克 / 文字估算 / 拍照+文字估算。
/// 估算结果先进入可编辑确认区，确认后才入账（借鉴 fud-ai 的流程）。
struct AddMealView: View {
    @EnvironmentObject var store: AppStore
    @EnvironmentObject var health: HealthKitManager
    @EnvironmentObject var ai: AIService
    @Environment(\.dismiss) private var dismiss

    enum Mode: String, CaseIterable, Identifiable {
        case manual = "手动", library = "食物库", text = "文字估算", photo = "拍照估算"
        var id: String { rawValue }
    }
    @State private var mode: Mode = .manual
    @State private var mealType: MealType = .lunch

    // 可编辑确认区（四种方式最终都汇到这里）
    @State private var name = ""
    @State private var kcal = 0
    @State private var protein = 0.0
    @State private var carbs = 0.0
    @State private var fat = 0.0
    @State private var note = ""

    // 食物库
    @State private var search = ""
    @State private var selectedFood: FoodItem?
    @State private var grams = 150.0

    // 文字 / 拍照（拍照补充说明独立存放，可与照片一起发给视觉模型）
    @State private var descText = ""
    @State private var photoNote = ""
    @State private var photoItem: PhotosPickerItem?
    @State private var photoData: Data?
    @State private var showCamera = false
    @State private var estimating = false
    @State private var errorText = ""

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    Picker("餐次", selection: $mealType) {
                        ForEach(MealType.allCases) { Text($0.rawValue).tag($0) }
                    }.pickerStyle(.segmented)
                    Picker("方式", selection: $mode) {
                        ForEach(Mode.allCases) { Text($0.rawValue).tag($0) }
                    }.pickerStyle(.segmented)

                    switch mode {
                    case .manual: manualSection
                    case .library: librarySection
                    case .text: textSection
                    case .photo: photoSection
                    }

                    if !errorText.isEmpty {
                        Text(errorText).foregroundStyle(.red).font(.subheadline)
                    }

                    confirmSection

                    Button {
                        save()
                    } label: {
                        Text("确认入账").font(.headline)
                            .frame(maxWidth: .infinity).padding(.vertical, 6)
                    }
                    .buttonStyle(PrimaryButtonStyle())
                    .disabled(kcal <= 0)
                }.padding()
            }
            .appBackground(accent: store.profile.accent.color)
            .navigationTitle("记一餐")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("取消") { dismiss() } } }
            .sheet(isPresented: $showCamera) {
                CameraPicker { data in photoData = data }.ignoresSafeArea()
            }
            .onChange(of: photoItem) { _, item in
                Task {
                    guard let item else { return }
                    if let data = try? await item.loadTransferable(type: Data.self) {
                        photoData = compressed(data)
                    }
                }
            }
        }
    }

    // MARK: 各方式

    private var manualSection: some View {
        Text("直接在下方确认区填名称与营养即可。").foregroundStyle(.secondary).glassCard()
    }

    private var librarySection: some View {
        VStack(alignment: .leading, spacing: 10) {
            TextField("搜索食物（如鸡胸、米饭）", text: $search)
                .textFieldStyle(.roundedBorder)
            let filtered = store.foods.filter {
                search.isEmpty || $0.name.localizedCaseInsensitiveContains(search)
            }
            ForEach(filtered.prefix(12)) { food in
                Button {
                    selectedFood = food
                    applyLibrary()
                } label: {
                    HStack {
                        Text(food.name).foregroundStyle(.primary)
                        Spacer()
                        Text("\(Int(food.kcalPer100g)) 千卡/100g").foregroundStyle(.secondary)
                        if selectedFood?.id == food.id {
                            Image(systemName: "checkmark.circle.fill")
                        }
                    }
                }
            }
            if selectedFood != nil {
                HStack {
                    Text("份量")
                    Slider(value: $grams, in: 10...600, step: 5)
                    Text("\(Int(grams))g").frame(width: 56, alignment: .trailing)
                }.onChange(of: grams) { _, _ in applyLibrary() }
            }
            Text("食物库可在「设置 → 食物库」增删改。").font(.footnote).foregroundStyle(.secondary)
        }.glassCard()
    }

    private var textSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(ai.isConfigured ? "用你配置的 AI 接口估算" : "未配置 AI 接口，将用本地规则粗估（可在设置里配置）")
                .font(.subheadline).foregroundStyle(.secondary)
            TextEditor(text: $descText).frame(minHeight: 90)
                .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(.secondary.opacity(0.3)))
            Text("例：一碗米饭、一块鸡胸肉、一个鸡蛋、一盘青菜").font(.footnote).foregroundStyle(.secondary)
            estimateButton(image: nil, text: descText, title: "开始估算", disabled: false)
        }.glassCard()
    }

    private var photoSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            if let photoData, let img = UIImage(data: photoData) {
                Image(uiImage: img).resizable().scaledToFit()
                    .frame(maxHeight: 240).clipShape(RoundedRectangle(cornerRadius: 16))
            }
            HStack {
                PhotosPicker(selection: $photoItem, matching: .images) {
                    Label("选照片", systemImage: "photo.on.rectangle")
                }.buttonStyle(.bordered)
                Button { showCamera = true } label: {
                    Label("拍照", systemImage: "camera")
                }.buttonStyle(.bordered)
            }
            VStack(alignment: .leading, spacing: 6) {
                Label("文字补充（可选，和照片一起发给 AI）", systemImage: "text.bubble")
                    .font(.subheadline.weight(.semibold))
                ZStack(alignment: .topLeading) {
                    TextEditor(text: $photoNote).frame(minHeight: 72)
                        .overlay(RoundedRectangle(cornerRadius: 10)
                            .strokeBorder(.secondary.opacity(0.3)))
                    if photoNote.isEmpty {
                        Text("例：米饭只吃半碗、鸡腿去皮、青菜少油、汤没喝")
                            .font(.subheadline).foregroundStyle(.secondary)
                            .padding(.horizontal, 8).padding(.vertical, 10)
                            .allowsHitTesting(false)
                    }
                }
                Text("照片看不出的分量、做法、实际吃掉多少，写在这里，AI 会按文字修正估算。")
                    .font(.footnote).foregroundStyle(.secondary)
            }
            Text(ai.isConfigured ? "照片和文字补充会一起发送到你配置的 AI 接口估算，照片随这餐存档在本机。"
                                 : "未配置 AI 接口：将按文字补充做本地粗估，照片随餐存档。配置视觉模型后可真正看图估算。")
                .font(.footnote).foregroundStyle(.secondary)
            if photoData == nil {
                Text("先选照片或拍照，再点估算；只想用文字估算可切到「文字估算」。")
                    .font(.footnote).foregroundStyle(.secondary)
            }
            estimateButton(image: photoData, text: photoNote,
                           title: photoNote.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                               ? "只看照片估算" : "照片 + 文字一起估算",
                           disabled: photoData == nil)
        }.glassCard()
    }

    private func estimateButton(image: Data?, text: String, title: String, disabled: Bool) -> some View {
        Button {
            Task { await runEstimate(image: image, text: text) }
        } label: {
            if estimating { ProgressView() } else { Text(title) }
        }.buttonStyle(PrimaryButtonStyle()).disabled(estimating || disabled)
    }

    private var confirmSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("确认（可修改）").font(.headline)
            TextField("名称", text: $name).textFieldStyle(.roundedBorder)
            numberRow("热量（千卡）", value: Binding(
                get: { Double(kcal) }, set: { kcal = Int($0.rounded()) }))
            numberRow("蛋白质（g）", value: $protein)
            numberRow("碳水（g）", value: $carbs)
            numberRow("脂肪（g）", value: $fat)
            if !note.isEmpty {
                Text(note).font(.footnote).foregroundStyle(.secondary)
            }
        }.glassCard()
    }

    private func numberRow(_ title: String, value: Binding<Double>) -> some View {
        HStack {
            Text(title); Spacer()
            TextField(title, value: value, format: .number)
                .keyboardType(.decimalPad).multilineTextAlignment(.trailing).frame(width: 90)
                .textFieldStyle(.roundedBorder)
        }
    }

    // MARK: 逻辑

    private func applyLibrary() {
        guard let food = selectedFood else { return }
        let ratio = grams / 100
        name = "\(food.name) \(Int(grams))g"
        kcal = Int((food.kcalPer100g * ratio).rounded())
        protein = (food.proteinPer100g * ratio * 10).rounded() / 10
        carbs = (food.carbsPer100g * ratio * 10).rounded() / 10
        fat = (food.fatPer100g * ratio * 10).rounded() / 10
        note = "按食物库每100g数据 × \(Int(grams))g 计算"
    }

    private func runEstimate(image: Data?, text: String) async {
        estimating = true; errorText = ""
        do {
            let est = try await ai.estimate(text: text, imageData: image)
            name = est.name; kcal = est.kcal
            protein = est.proteinG; carbs = est.carbsG; fat = est.fatG
            note = (est.isLocalEstimate ? "" : "AI 估算：") + est.note
        } catch {
            // 接口失败时本地兜底，不让记录中断
            let est = AIService.localEstimate(text: text)
            name = est.name; kcal = est.kcal
            protein = est.proteinG; carbs = est.carbsG; fat = est.fatG
            note = est.note
            errorText = "AI 接口失败，已改用本地估算：\(error.localizedDescription)"
        }
        estimating = false
    }

    private func compressed(_ data: Data) -> Data {
        guard let img = UIImage(data: data) else { return data }
        let maxSide: CGFloat = 1024
        let scale = min(1, maxSide / max(img.size.width, img.size.height))
        let size = CGSize(width: img.size.width * scale, height: img.size.height * scale)
        let renderer = UIGraphicsImageRenderer(size: size)
        let resized = renderer.image { _ in img.draw(in: CGRect(origin: .zero, size: size)) }
        return resized.jpegData(compressionQuality: 0.7) ?? data
    }

    private func save() {
        let supplement = photoNote.trimmingCharacters(in: .whitespacesAndNewlines)
        let finalNote = (mode == .photo && !supplement.isEmpty)
            ? (note.isEmpty ? "补充：\(supplement)" : "\(note)（补充：\(supplement)）")
            : note
        let meal = MealEntry(date: Date(), type: mealType,
                             name: name.isEmpty ? mealType.rawValue : name,
                             kcal: kcal, proteinG: protein, carbsG: carbs, fatG: fat,
                             note: finalNote, photoData: mode == .photo ? photoData : nil)
        store.addMeal(meal)
        if health.authorized {
            Task {
                do {
                    try await health.writeMeal(meal)
                    store.markSynced(id: meal.id)
                } catch { /* 健康写入失败不影响本机记录 */ }
            }
        }
        dismiss()
    }
}

/// 相机拍照（UIImagePickerController 包装）
struct CameraPicker: UIViewControllerRepresentable {
    var onImage: (Data) -> Void
    @Environment(\.dismiss) private var dismiss

    func makeUIViewController(context: Context) -> UIImagePickerController {
        let picker = UIImagePickerController()
        picker.sourceType = UIImagePickerController.isSourceTypeAvailable(.camera) ? .camera : .photoLibrary
        picker.delegate = context.coordinator
        return picker
    }
    func updateUIViewController(_ vc: UIImagePickerController, context: Context) {}
    func makeCoordinator() -> Coordinator { Coordinator(self) }

    final class Coordinator: NSObject, UIImagePickerControllerDelegate, UINavigationControllerDelegate {
        let parent: CameraPicker
        init(_ parent: CameraPicker) { self.parent = parent }
        func imagePickerController(_ picker: UIImagePickerController,
                                   didFinishPickingMediaWithInfo info: [UIImagePickerController.InfoKey: Any]) {
            if let img = info[.originalImage] as? UIImage,
               let data = img.jpegData(compressionQuality: 0.8) {
                parent.onImage(data)
            }
            parent.dismiss()
        }
        func imagePickerControllerDidCancel(_ picker: UIImagePickerController) { parent.dismiss() }
    }
}
