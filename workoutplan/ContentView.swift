//
//  ContentView.swift
//  workoutplan
//
//  Created by Casper van Huisstede on 06/02/2026.
//

import Charts
import SwiftUI

// MARK: - Data Models

struct EditingExerciseInfo: Identifiable {
    let id = UUID()
    let workoutId: UUID
    let exerciseIndex: Int
    let exercise: Exercise
}

struct WeightEntry: Identifiable, Codable, Hashable {
    var id = UUID()
    var date: Date
    var weight: Int
}

struct Exercise: Identifiable, Codable, Hashable {
    var id = UUID()
    var name: String
    var sets: Int
    var reps: Int
    var weight: Int
    var weightHistory: [WeightEntry] = []

    enum CodingKeys: String, CodingKey {
        case id, name, sets, reps, weight, weightHistory
    }

    init(
        id: UUID = UUID(),
        name: String,
        sets: Int,
        reps: Int,
        weight: Int,
        weightHistory: [WeightEntry] = []
    ) {
        self.id = id
        self.name = name
        self.sets = sets
        self.reps = reps
        self.weight = weight
        self.weightHistory = weightHistory
    }

    // Custom decoder so older saved data (which has no weightHistory field)
    // still loads correctly. Missing field = empty history.
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.id = try c.decodeIfPresent(UUID.self, forKey: .id) ?? UUID()
        self.name = try c.decode(String.self, forKey: .name)
        self.sets = try c.decode(Int.self, forKey: .sets)
        self.reps = try c.decode(Int.self, forKey: .reps)
        self.weight = try c.decode(Int.self, forKey: .weight)
        self.weightHistory = try c.decodeIfPresent([WeightEntry].self, forKey: .weightHistory) ?? []
    }
}

struct Workout: Identifiable, Codable {
    var id = UUID()
    var name: String
    var exercises: [Exercise]
}

extension Workout: Equatable {
    static func == (lhs: Workout, rhs: Workout) -> Bool {
        lhs.id == rhs.id &&
        lhs.name == rhs.name &&
        lhs.exercises == rhs.exercises
    }
}

extension Workout: Hashable {
    func hash(into hasher: inout Hasher) {
        hasher.combine(id)
    }
}

extension UUID: @retroactive Identifiable {
    public var id: UUID { self }
}

// MARK: - Liquid Glass Helpers

struct GlassCard<Content: View>: View {
    var cornerRadius: CGFloat = 20
    var material: Material = .ultraThinMaterial
    @ViewBuilder let content: Content

    var body: some View {
        content
            .background(material, in: RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .strokeBorder(.white.opacity(0.2), lineWidth: 0.5)
            )
            .shadow(color: .black.opacity(0.08), radius: 12, x: 0, y: 4)
    }
}

struct GlassButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.96 : 1.0)
            .opacity(configuration.isPressed ? 0.8 : 1.0)
            .animation(.easeInOut(duration: 0.15), value: configuration.isPressed)
    }
}

extension View {
    @ViewBuilder
    func if_iOS26GlassEffect() -> some View {
        if #available(iOS 26.0, *) {
            self.glassEffect(.regular.interactive(), in: .rect(cornerRadius: 16))
        } else {
            self
                .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                        .strokeBorder(.white.opacity(0.25), lineWidth: 0.5)
                )
                .shadow(color: .black.opacity(0.06), radius: 8, x: 0, y: 3)
        }
    }

    @ViewBuilder
    func if_iOS26GlassEffect(in shape: some InsettableShape) -> some View {
        if #available(iOS 26.0, *) {
            self.glassEffect(.regular.interactive(), in: shape)
        } else {
            self
                .background(.ultraThinMaterial, in: shape)
        }
    }
}

// MARK: - ContentView

struct ContentView: View {
    @AppStorage("workouts") private var workoutsData = Data()
    @State private var workouts: [Workout] = []
    @State private var showingAddWorkout = false
    @State private var editingWorkout: Workout?
    @State private var editingExerciseInWorkout: EditingExerciseInfo?
    @State private var addingExerciseToWorkoutId: UUID?
    @Namespace private var animation
    @State private var navigationPath = NavigationPath()

    // Edit mode for reordering
    @State private var isEditMode = false

    var body: some View {
        NavigationStack(path: $navigationPath) {
            ZStack {
                // Adaptive gradient background
                LinearGradient(
                    colors: [
                        Color(.systemBackground),
                        Color(.systemBackground).opacity(0.95),
                        Color.blue.opacity(0.03)
                    ],
                    startPoint: .top,
                    endPoint: .bottom
                )
                .ignoresSafeArea()

                ScrollView {
                    VStack(spacing: 20) {
                        if workouts.isEmpty {
                            VStack(spacing: 16) {
                                Image(systemName: "figure.strengthtraining.traditional")
                                    .font(.system(size: 56, weight: .light))
                                    .foregroundStyle(.secondary.opacity(0.6))
                                Text("No workouts yet")
                                    .font(.title3)
                                    .fontWeight(.semibold)
                                Text("Add your first workout to get started")
                                    .font(.subheadline)
                                    .foregroundStyle(.secondary)
                            }
                            .padding(.vertical, 32)
                            .padding(.horizontal, 24)
                            .frame(maxWidth: .infinity)
                            .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 24, style: .continuous))
                            .overlay(
                                RoundedRectangle(cornerRadius: 24, style: .continuous)
                                    .strokeBorder(.white.opacity(0.2), lineWidth: 0.5)
                            )
                            .shadow(color: .black.opacity(0.06), radius: 16, x: 0, y: 6)
                            .padding(.horizontal)
                            .padding(.top, 60)
                        } else {
                            ForEach($workouts) { $workout in
                                WorkoutSection(
                                    workout: $workout,
                                    isEditMode: isEditMode,
                                    onEdit: {
                                        editingWorkout = workout
                                    },
                                    onDelete: {
                                        deleteWorkout(workout)
                                    },
                                    onEditExercise: { index, exercise in
                                        editingExerciseInWorkout = EditingExerciseInfo(workoutId: workout.id, exerciseIndex: index, exercise: exercise)
                                    },
                                    onAddExercise: {
                                        addingExerciseToWorkoutId = workout.id
                                    },
                                    onSaveExercise: { updatedExercise in
                                        if let exerciseIndex = workout.exercises.firstIndex(where: { $0.id == updatedExercise.id }) {
                                            workout.exercises[exerciseIndex] = updatedExercise
                                            saveWorkouts()
                                        }
                                    },
                                    onReorder: {
                                        saveWorkouts()
                                    },
                                    onLongPress: {
                                        withAnimation(.easeInOut(duration: 0.25)) {
                                            isEditMode = true
                                        }
                                        let impactFeedback = UIImpactFeedbackGenerator(style: .medium)
                                        impactFeedback.impactOccurred()
                                    },
                                    onNavigate: { exercise in
                                        navigationPath.append(exercise)
                                    }
                                )
                            }
                        }
                    }
                    .padding(.vertical)
                    .padding(.bottom, isEditMode ? 80 : 0)
                }

                // Sticky "Done" panel
                if isEditMode {
                    VStack(spacing: 0) {
                        Spacer()
                        VStack(spacing: 0) {
                            Button {
                                withAnimation(.easeInOut(duration: 0.25)) {
                                    isEditMode = false
                                }
                            } label: {
                                Text("Done")
                                    .font(.headline)
                                    .fontWeight(.semibold)
                                    .foregroundStyle(.white)
                                    .frame(maxWidth: .infinity)
                                    .frame(height: 52)
                                    .background(.blue, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                            }
                            .buttonStyle(GlassButtonStyle())
                            .padding(.horizontal, 20)
                            .padding(.top, 16)
                            .padding(.bottom, 48)
                        }
                        .background(
                            LinearGradient(
                                colors: [Color(.systemBackground).opacity(0), Color(.systemBackground)],
                                startPoint: .top,
                                endPoint: UnitPoint(x: 0.5, y: 0.4)
                            )
                            .allowsHitTesting(false)
                        )
                    }
                    .ignoresSafeArea(.container, edges: .bottom)
                    .transition(.move(edge: .bottom).combined(with: .opacity))
                    .zIndex(99)
                }
            }
            .navigationTitle("Workouts")
            .toolbar(isEditMode ? .hidden : .visible, for: .tabBar)
            .animation(.easeInOut(duration: 0.25), value: isEditMode)
            .toolbarBackground(.ultraThinMaterial, for: .navigationBar)
            .toolbar {
                ToolbarItem(placement: .primaryAction) {
                    Button {
                        showingAddWorkout = true
                    } label: {
                        Image(systemName: "plus")
                            .fontWeight(.semibold)
                    }
                    .buttonStyle(.borderedProminent)
                }
            }
            .navigationDestination(for: Exercise.self) { exercise in
                ExerciseDetailView(exercise: exercise, onSave: { updatedExercise in
                    for wi in workouts.indices {
                        if let ei = workouts[wi].exercises.firstIndex(where: { $0.id == updatedExercise.id }) {
                            workouts[wi].exercises[ei] = updatedExercise
                            saveWorkouts()
                            break
                        }
                    }
                })
            }
            .sheet(isPresented: $showingAddWorkout) {
                WorkoutEditView(onSave: { workout in
                    workouts.append(workout)
                    saveWorkouts()
                })
            }
            .sheet(item: $editingWorkout) { workout in
                WorkoutEditView(workout: workout, onSave: { updatedWorkout in
                    if let index = workouts.firstIndex(where: { $0.id == updatedWorkout.id }) {
                        workouts[index] = updatedWorkout
                        saveWorkouts()
                    }
                })
            }
            .sheet(item: $editingExerciseInWorkout) { editInfo in
                ExerciseEditView(exercise: editInfo.exercise, onSave: { updatedExercise in
                    if let workoutIndex = workouts.firstIndex(where: { $0.id == editInfo.workoutId }) {
                        workouts[workoutIndex].exercises[editInfo.exerciseIndex] = updatedExercise
                        saveWorkouts()
                    }
                })
            }
            .sheet(item: $addingExerciseToWorkoutId) { workoutId in
                ExerciseEditView(onSave: { newExercise in
                    if let workoutIndex = workouts.firstIndex(where: { $0.id == workoutId }) {
                        workouts[workoutIndex].exercises.append(newExercise)
                        saveWorkouts()
                    }
                })
            }
        }
        .onAppear {
            loadWorkouts()
        }
    }

    func loadWorkouts() {
        if let decoded = try? JSONDecoder().decode([Workout].self, from: workoutsData) {
            workouts = decoded

            // One-time migration: any exercise with no history yet gets a
            // starter data point so its progress chart isn't empty.
            var didSeed = false
            for wi in workouts.indices {
                for ei in workouts[wi].exercises.indices
                where workouts[wi].exercises[ei].weightHistory.isEmpty {
                    let seed = WeightEntry(date: Date(), weight: workouts[wi].exercises[ei].weight)
                    workouts[wi].exercises[ei].weightHistory = [seed]
                    didSeed = true
                }
            }
            if didSeed {
                saveWorkouts()
            }
        }
    }

    func saveWorkouts() {
        if let encoded = try? JSONEncoder().encode(workouts) {
            workoutsData = encoded
        }
    }

    func deleteWorkout(_ workout: Workout) {
        workouts.removeAll { $0.id == workout.id }
        saveWorkouts()
    }
}

// MARK: - WorkoutSection

struct WorkoutSection: View {
    @Binding var workout: Workout
    let isEditMode: Bool
    let onEdit: () -> Void
    let onDelete: () -> Void
    let onEditExercise: (Int, Exercise) -> Void
    let onAddExercise: () -> Void
    let onSaveExercise: (Exercise) -> Void
    let onReorder: () -> Void
    let onLongPress: () -> Void
    let onNavigate: (Exercise) -> Void


    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            // Header
            HStack {
                VStack(alignment: .leading, spacing: 4) {
                    Text(workout.name)
                        .font(.title2)
                        .fontWeight(.bold)
                    Text("\(workout.exercises.count) exercise\(workout.exercises.count == 1 ? "" : "s")")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Spacer()
                Menu {
                    Button {
                        onEdit()
                    } label: {
                        Label("Edit", systemImage: "pencil")
                    }
                    if !isEditMode {
                        Button {
                            onLongPress()
                        } label: {
                            Label("Reorder Exercises", systemImage: "arrow.up.arrow.down")
                        }
                    }
                    Button(role: .destructive) {
                        onDelete()
                    } label: {
                        Label("Delete", systemImage: "trash")
                    }
                } label: {
                    Image(systemName: "ellipsis.circle.fill")
                        .font(.title3)
                        .foregroundStyle(.secondary.opacity(0.6))
                        .symbolRenderingMode(.hierarchical)
                }
            }

            if workout.exercises.isEmpty {
                // Placeholder add-exercise button
                Button {
                    onAddExercise()
                } label: {
                    Label("Add exercise", systemImage: "plus")
                        .fontWeight(.semibold)
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.bordered)
                .controlSize(.large)
            } else if isEditMode {
                // Edit mode: drag to reorder
                ReorderableExerciseList(
                    exercises: $workout.exercises,
                    onEditExercise: onEditExercise,
                    onReorder: onReorder
                )
            } else {
                // Normal mode: tappable cards
                VStack(spacing: 10) {
                    ForEach(Array(workout.exercises.enumerated()), id: \.element.id) { index, exercise in
                        ExerciseCardCompact(exercise: exercise, onEdit: {
                            onEditExercise(index, exercise)
                        })
                        .contentShape(Rectangle())
                        .onTapGesture {
                            onNavigate(exercise)
                        }
                        .onLongPressGesture(minimumDuration: 0.5) {
                            onLongPress()
                        }
                    }
                }
            }
        }
        .padding(20)
        .background(.thinMaterial, in: RoundedRectangle(cornerRadius: 24, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 24, style: .continuous)
                .strokeBorder(.white.opacity(0.2), lineWidth: 0.5)
        )
        .shadow(color: .black.opacity(0.06), radius: 16, x: 0, y: 6)
        .padding(.horizontal)
    }
}

// MARK: - ReorderableExerciseList

struct ReorderableExerciseList: View {
    @Binding var exercises: [Exercise]
    let onEditExercise: (Int, Exercise) -> Void
    let onReorder: () -> Void
    @State private var rowHeights: [UUID: CGFloat] = [:]

    private var totalHeight: CGFloat {
        let heights = exercises.map { rowHeights[$0.id] ?? 80 }
        return heights.reduce(0, +)
    }

    var body: some View {
        List {
            ForEach(Array(exercises.enumerated()), id: \.element.id) { index, exercise in
                ExerciseCardCompact(exercise: exercise, onEdit: {
                    onEditExercise(index, exercise)
                })
                .listRowInsets(EdgeInsets(top: 5, leading: 0, bottom: 5, trailing: 16))
                .listRowSeparator(.hidden)
                .listRowBackground(Color.clear)
                .overlay(
                    GeometryReader { geo in
                        Color.clear.preference(key: RowHeightPreferenceKey.self, value: [exercise.id: geo.size.height + 10])
                    }
                )
            }
            .onMove { from, to in
                exercises.move(fromOffsets: from, toOffset: to)
                onReorder()
            }
        }
        .listStyle(.plain)
        .scrollDisabled(true)
        .scrollContentBackground(.hidden)
        .environment(\.editMode, .constant(.active))
        .frame(height: totalHeight)
        .onPreferenceChange(RowHeightPreferenceKey.self) { heights in
            rowHeights.merge(heights) { _, new in new }
        }
    }
}

private struct RowHeightPreferenceKey: PreferenceKey {
    static var defaultValue: [UUID: CGFloat] = [:]
    static func reduce(value: inout [UUID: CGFloat], nextValue: () -> [UUID: CGFloat]) {
        value.merge(nextValue()) { _, new in new }
    }
}

// MARK: - ExerciseCardCompact

struct ExerciseCardCompact: View {
    let exercise: Exercise
    var onEdit: (() -> Void)? = nil

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            // Title row with edit button
            HStack(alignment: .top) {
                Text(exercise.name)
                    .font(.system(size: 17, weight: .semibold))
                    .lineLimit(2)
                    .truncationMode(.tail)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)

                Button {
                    onEdit?()
                } label: {
                    Image(systemName: "pencil.circle.fill")
                        .font(.system(size: 20))
                        .foregroundStyle(.blue)
                        .symbolRenderingMode(.hierarchical)
                }
            }

            Text("\(exercise.weight) kg, \(exercise.sets) sets of \(exercise.reps) reps")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .padding(20)
        .frame(maxWidth: .infinity, alignment: .topLeading)
        .if_iOS26GlassEffect()
    }
}

struct ExerciseMetricCell: View {
    let value: String
    let label: String
    var dimmed: Bool = false

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 4) {
            Text(value)
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(dimmed ? .secondary : .primary)
                .fixedSize(horizontal: true, vertical: false)
            Text(label)
                .font(.system(size: 12, weight: .regular))
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: true, vertical: false)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .gridColumnAlignment(.leading)
    }
}

// MARK: - WorkoutEditView

struct WorkoutEditView: View {
    @Environment(\.dismiss) private var dismiss
    let onSave: (Workout) -> Void
    let isEditing: Bool
    let existingWorkout: Workout?

    @State private var name: String
    @State private var exercises: [Exercise]
    @State private var showingAddExercise = false
    @State private var editingExercise: Exercise?
    @State private var editingExerciseIndex: Int?

    init(workout: Workout? = nil, onSave: @escaping (Workout) -> Void) {
        self.onSave = onSave
        self.isEditing = (workout != nil)
        self.existingWorkout = workout

        _name = State(initialValue: workout?.name ?? "")
        _exercises = State(initialValue: workout?.exercises ?? [])
    }

    var body: some View {
        NavigationStack {
            ZStack {
                Color(.systemGroupedBackground)
                    .ignoresSafeArea()

                ScrollView {
                    VStack(spacing: 20) {
                        // Workout name card
                        VStack(alignment: .leading, spacing: 8) {
                            Text("Workout Name")
                                .font(.subheadline)
                                .fontWeight(.medium)
                                .foregroundStyle(.secondary)
                            TextField("", text: $name)
                                .font(.title2)
                                .fontWeight(.bold)
                                .textFieldStyle(.plain)
                        }
                        .padding(20)
                        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
                        .overlay(
                            RoundedRectangle(cornerRadius: 20, style: .continuous)
                                .strokeBorder(.white.opacity(0.2), lineWidth: 0.5)
                        )
                        .shadow(color: .black.opacity(0.05), radius: 10, x: 0, y: 4)

                        // Exercises card
                        VStack(alignment: .leading, spacing: 14) {
                            HStack {
                                Text("Exercises")
                                    .font(.headline)
                                Spacer()
                                Button {
                                    showingAddExercise = true
                                } label: {
                                    Label("Add Exercise", systemImage: "plus.circle.fill")
                                        .font(.subheadline)
                                        .fontWeight(.medium)
                                }
                            }

                            if exercises.isEmpty {
                                Text("No exercises added yet")
                                    .font(.subheadline)
                                    .foregroundStyle(.secondary)
                                    .frame(maxWidth: .infinity)
                                    .padding(.vertical, 36)
                            } else {
                                ForEach(Array(exercises.enumerated()), id: \.element.id) { index, exercise in
                                    HStack {
                                        VStack(alignment: .leading, spacing: 4) {
                                            Text(exercise.name)
                                                .font(.subheadline)
                                                .fontWeight(.medium)
                                            Text("\(exercise.sets) sets × \(exercise.reps) reps\(exercise.weight > 0 ? " @ \(exercise.weight)kg" : "")")
                                                .font(.caption)
                                                .foregroundStyle(.secondary)
                                        }
                                        Spacer()
                                        Button {
                                            editingExerciseIndex = index
                                            editingExercise = exercise
                                        } label: {
                                            Image(systemName: "pencil.circle.fill")
                                                .foregroundStyle(.blue)
                                                .symbolRenderingMode(.hierarchical)
                                        }
                                        Button {
                                            exercises.remove(at: index)
                                        } label: {
                                            Image(systemName: "trash.circle.fill")
                                                .foregroundStyle(.red)
                                                .symbolRenderingMode(.hierarchical)
                                        }
                                    }
                                    .padding(14)
                                    .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                                    .overlay(
                                        RoundedRectangle(cornerRadius: 14, style: .continuous)
                                            .strokeBorder(.white.opacity(0.15), lineWidth: 0.5)
                                    )
                                }
                            }
                        }
                        .padding(20)
                        .background(.thinMaterial, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
                        .overlay(
                            RoundedRectangle(cornerRadius: 20, style: .continuous)
                                .strokeBorder(.white.opacity(0.2), lineWidth: 0.5)
                        )
                        .shadow(color: .black.opacity(0.05), radius: 10, x: 0, y: 4)
                    }
                    .padding()
                }
            }
            .navigationTitle(isEditing ? "Edit Workout" : "New Workout")
            .navigationBarTitleDisplayMode(.inline)
            .toolbarBackground(.ultraThinMaterial, for: .navigationBar)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") {
                        dismiss()
                    }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        let workout = Workout(
                            id: existingWorkout?.id ?? UUID(),
                            name: name,
                            exercises: exercises
                        )
                        onSave(workout)
                        dismiss()
                    }
                    .buttonStyle(.borderedProminent)
                    .fontWeight(.semibold)
                    .disabled(name.isEmpty)
                }
            }
            .sheet(isPresented: $showingAddExercise) {
                ExerciseEditView(onSave: { exercise in
                    exercises.append(exercise)
                })
            }
            .sheet(item: $editingExercise) { exercise in
                ExerciseEditView(exercise: exercise, onSave: { updatedExercise in
                    if let index = editingExerciseIndex {
                        exercises[index] = updatedExercise
                    }
                })
            }
        }
    }
}

// MARK: - InfoItem

struct InfoItem: View {
    let icon: String
    let label: String
    let value: String

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: icon)
                .foregroundStyle(.blue)
                .frame(width: 22)
            VStack(alignment: .leading, spacing: 2) {
                Text(label)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Text(value)
                    .font(.subheadline)
                    .fontWeight(.medium)
            }
        }
    }
}

// MARK: - ExerciseDetailView

struct ExerciseDetailView: View {
    @State private var exercise: Exercise
    let onSave: ((Exercise) -> Void)?
    @State private var showingEditSheet = false

    init(exercise: Exercise, onSave: ((Exercise) -> Void)? = nil) {
        _exercise = State(initialValue: exercise)
        self.onSave = onSave
    }

    var body: some View {
        ZStack {
            LinearGradient(
                colors: [
                    Color(.systemBackground),
                    Color(.systemBackground).opacity(0.95),
                    Color.blue.opacity(0.03)
                ],
                startPoint: .top,
                endPoint: .bottom
            )
            .ignoresSafeArea()

            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    Text(exercise.name)
                        .font(.largeTitle)
                        .fontWeight(.bold)

                    // Weight progress chart
                    WeightHistoryChart(history: exercise.weightHistory)

                    VStack(spacing: 14) {
                        // Sets & Reps
                        HStack(spacing: 14) {
                            DetailStatCard(icon: "repeat", value: "\(exercise.sets)", label: "Sets")
                            DetailStatCard(icon: "number", value: "\(exercise.reps)", label: "Reps")
                        }

                        // Weight
                        if exercise.weight > 0 {
                            HStack {
                                Image(systemName: "dumbbell.fill")
                                    .font(.title2)
                                    .foregroundStyle(.blue)
                                Text("Weight")
                                    .font(.headline)
                                Spacer()
                                Text("\(exercise.weight) kg")
                                    .font(.title2)
                                    .fontWeight(.bold)
                            }
                            .padding(18)
                            .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
                            .overlay(
                                RoundedRectangle(cornerRadius: 18, style: .continuous)
                                    .strokeBorder(.white.opacity(0.2), lineWidth: 0.5)
                            )
                            .shadow(color: .black.opacity(0.05), radius: 10, x: 0, y: 4)
                        }

                    }
                }
                .padding()
            }
        }
        .navigationBarTitleDisplayMode(.inline)
        .toolbarBackground(.ultraThinMaterial, for: .navigationBar)
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button {
                    showingEditSheet = true
                } label: {
                    Text("Edit")
                        .fontWeight(.semibold)
                }
            }
        }
        .sheet(isPresented: $showingEditSheet) {
            ExerciseEditView(exercise: exercise, onSave: { updatedExercise in
                exercise = updatedExercise
                onSave?(updatedExercise)
            })
        }
    }
}

struct DetailStatCard: View {
    let icon: String
    let value: String
    let label: String

    var body: some View {
        VStack(spacing: 8) {
            Image(systemName: icon)
                .font(.title)
                .foregroundStyle(.blue)
            Text(value)
                .font(.title)
                .fontWeight(.bold)
            Text(label)
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity)
        .padding(18)
        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .strokeBorder(.white.opacity(0.2), lineWidth: 0.5)
        )
        .shadow(color: .black.opacity(0.05), radius: 10, x: 0, y: 4)
    }
}

// MARK: - WeightHistoryChart

struct WeightHistoryChart: View {
    let history: [WeightEntry]

    private var sortedHistory: [WeightEntry] {
        history.sorted { $0.date < $1.date }
    }

    private var weightRange: ClosedRange<Int> {
        let weights = sortedHistory.map(\.weight)
        guard let minW = weights.min(), let maxW = weights.max() else {
            return 0...10
        }
        // Add a little headroom above and below so the line isn't flat against the edges.
        let padding = max(1, (maxW - minW) / 4)
        return (minW - padding)...(maxW + padding)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Image(systemName: "chart.line.uptrend.xyaxis")
                    .font(.headline)
                    .foregroundStyle(.blue)
                Text("Weight Progress")
                    .font(.headline)
                Spacer()
                if let latest = sortedHistory.last {
                    Text("\(latest.weight) kg")
                        .font(.subheadline)
                        .fontWeight(.semibold)
                        .foregroundStyle(.secondary)
                }
            }

            if sortedHistory.count >= 2 {
                Chart(sortedHistory) { entry in
                    LineMark(
                        x: .value("Date", entry.date),
                        y: .value("Weight", entry.weight)
                    )
                    .foregroundStyle(.blue)
                    .interpolationMethod(.catmullRom)
                    .lineStyle(StrokeStyle(lineWidth: 2.5, lineCap: .round))

                    PointMark(
                        x: .value("Date", entry.date),
                        y: .value("Weight", entry.weight)
                    )
                    .foregroundStyle(.blue)
                    .symbolSize(60)
                }
                .chartYScale(domain: weightRange)
                .chartYAxis {
                    AxisMarks(position: .leading) { value in
                        AxisGridLine()
                        AxisValueLabel {
                            if let intValue = value.as(Int.self) {
                                Text("\(intValue)")
                                    .font(.caption2)
                            }
                        }
                    }
                }
                .chartXAxis {
                    AxisMarks { value in
                        AxisGridLine()
                        AxisValueLabel(format: .dateTime.month(.abbreviated).day(),
                                       centered: true)
                            .font(.caption2)
                    }
                }
                .frame(height: 180)
            } else {
                // Empty / single-point state
                VStack(spacing: 8) {
                    Image(systemName: "chart.line.flattrend.xyaxis")
                        .font(.title2)
                        .foregroundStyle(.secondary.opacity(0.6))
                    Text("Update the weight a few times to start tracking progress")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                }
                .frame(maxWidth: .infinity)
                .frame(height: 120)
            }
        }
        .padding(18)
        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .strokeBorder(.white.opacity(0.2), lineWidth: 0.5)
        )
        .shadow(color: .black.opacity(0.05), radius: 10, x: 0, y: 4)
    }
}

// MARK: - ExerciseEditView

struct ExerciseEditView: View {
    @Environment(\.dismiss) private var dismiss
    let onSave: (Exercise) -> Void
    let isEditing: Bool
    let existingExercise: Exercise?

    @State private var name: String
    @State private var sets: Int
    @State private var reps: Int
    @State private var weight: Int

    @State private var setsText: String
    @State private var repsText: String
    @State private var weightText: String

    init(exercise: Exercise? = nil, onSave: @escaping (Exercise) -> Void) {
        self.onSave = onSave
        self.isEditing = (exercise != nil)
        self.existingExercise = exercise

        let initialSets = exercise?.sets ?? 3
        let initialReps = exercise?.reps ?? 10
        let initialWeight = exercise?.weight ?? 0

        _name = State(initialValue: exercise?.name ?? "")
        _sets = State(initialValue: initialSets)
        _reps = State(initialValue: initialReps)
        _weight = State(initialValue: initialWeight)

        _setsText = State(initialValue: "\(initialSets)")
        _repsText = State(initialValue: "\(initialReps)")
        _weightText = State(initialValue: initialWeight > 0 ? "\(initialWeight)" : "")
    }

    var body: some View {
        NavigationStack {
            ZStack {
                Color(.systemGroupedBackground)
                    .ignoresSafeArea()

                ScrollView {
                    VStack(spacing: 16) {
                        // Exercise name
                        GlassCard(cornerRadius: 20, material: .ultraThinMaterial) {
                            VStack(alignment: .leading, spacing: 8) {
                                Text("Exercise Name")
                                    .font(.subheadline)
                                    .fontWeight(.medium)
                                    .foregroundStyle(.secondary)
                                TextField("", text: $name)
                                    .font(.title)
                                    .fontWeight(.bold)
                                    .textFieldStyle(.plain)
                            }
                            .padding(20)
                        }

                        // Sets
                        GlassCard(cornerRadius: 20, material: .ultraThinMaterial) {
                            StepperField(
                                label: "Sets",
                                text: $setsText,
                                value: $sets,
                                range: 1...99,
                                step: 1
                            )
                            .padding(20)
                        }

                        // Reps
                        GlassCard(cornerRadius: 20, material: .ultraThinMaterial) {
                            StepperField(
                                label: "Repetitions per Set",
                                text: $repsText,
                                value: $reps,
                                range: 1...999,
                                step: 1
                            )
                            .padding(20)
                        }

                        // Weight
                        GlassCard(cornerRadius: 20, material: .ultraThinMaterial) {
                            StepperField(
                                label: "Weight (kg)",
                                text: $weightText,
                                value: $weight,
                                range: 0...999,
                                step: 1,
                                placeholder: "0",
                                allowsEmpty: true
                            )
                            .padding(20)
                        }

                    }
                    .padding()
                }
            }
            .navigationTitle(isEditing ? "Edit Exercise" : "New Exercise")
            .navigationBarTitleDisplayMode(.inline)
            .toolbarBackground(.ultraThinMaterial, for: .navigationBar)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") {
                        dismiss()
                    }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        // Start from whatever history this exercise already had
                        var history = existingExercise?.weightHistory ?? []

                        // Log a new data point if this is a new exercise, or if
                        // the weight changed compared to what was saved before.
                        let isNew = existingExercise == nil
                        let weightChanged = existingExercise?.weight != weight
                        if isNew || weightChanged {
                            history.append(WeightEntry(date: Date(), weight: weight))
                        }

                        let exercise = Exercise(
                            id: existingExercise?.id ?? UUID(),
                            name: name,
                            sets: sets,
                            reps: reps,
                            weight: weight,
                            weightHistory: history
                        )
                        onSave(exercise)
                        dismiss()
                    }
                    .buttonStyle(.borderedProminent)
                    .fontWeight(.semibold)
                    .disabled(name.isEmpty)
                }
            }
        }
    }
}

// MARK: - StepperField

struct StepperField: View {
    let label: String
    @Binding var text: String
    @Binding var value: Int
    let range: ClosedRange<Int>
    var step: Int = 1
    var placeholder: String = ""
    var allowsEmpty: Bool = false

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(label)
                .font(.subheadline)
                .fontWeight(.medium)
                .foregroundStyle(.secondary)
            HStack {
                TextField(placeholder, text: $text)
                    .font(.title2)
                    .fontWeight(.semibold)
                    .keyboardType(.numberPad)
                    .frame(width: 80)
                    .onChange(of: text) { oldValue, newValue in
                        if let v = Int(newValue), range.contains(v) {
                            value = v
                        } else if newValue.isEmpty {
                            value = allowsEmpty ? 0 : range.lowerBound
                        }
                    }
                Spacer()
                HStack(spacing: 16) {
                    Button {
                        let newVal = value - step
                        if newVal >= range.lowerBound {
                            value = newVal
                            text = (allowsEmpty && value == 0) ? "" : "\(value)"
                        }
                    } label: {
                        Image(systemName: "minus.circle.fill")
                            .font(.system(size: 32))
                            .symbolRenderingMode(.hierarchical)
                            .foregroundStyle(value > range.lowerBound ? .blue : .gray.opacity(0.4))
                    }
                    .disabled(value <= range.lowerBound)

                    Button {
                        let newVal = value + step
                        if newVal <= range.upperBound {
                            value = newVal
                            text = "\(value)"
                        }
                    } label: {
                        Image(systemName: "plus.circle.fill")
                            .font(.system(size: 32))
                            .symbolRenderingMode(.hierarchical)
                            .foregroundStyle(value < range.upperBound ? .blue : .gray.opacity(0.4))
                    }
                    .disabled(value >= range.upperBound)
                }
            }
        }
    }
}
