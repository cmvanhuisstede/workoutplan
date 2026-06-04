//
//  IntervalView.swift
//  workoutplan
//

import AVFoundation
import SwiftUI

enum TimerPhase {
    case getReady, work, rest
}

@MainActor
final class TimerAnnouncer {
    private let synthesizer = AVSpeechSynthesizer()
    private let voiceID: String? = {
        AVSpeechSynthesisVoice.speechVoices()
            .first { $0.language.hasPrefix("en") && $0.name == "Samantha" }?.identifier
    }()

    init() {
        configureAudioSession()
    }

    private func configureAudioSession() {
        do {
            let session = AVAudioSession.sharedInstance()
            try session.setCategory(.playback, mode: .voicePrompt, options: [.mixWithOthers])
            try session.setActive(true)
        } catch {
            print("Failed to configure audio session: \(error)")
        }
    }

    func announce(_ phase: TimerPhase) {
        let text: String
        switch phase {
        case .getReady: text = "Get ready"
        case .work: text = "Go!"
        case .rest: text = "Rest"
        }
        let utterance = AVSpeechUtterance(string: text)
        utterance.rate = AVSpeechUtteranceDefaultSpeechRate
        if let voiceID {
            utterance.voice = AVSpeechSynthesisVoice(identifier: voiceID)
        } else {
            utterance.voice = AVSpeechSynthesisVoice(language: "en-US")
        }
        synthesizer.stopSpeaking(at: .immediate)
        synthesizer.speak(utterance)
    }

    func speak(_ text: String) {
        let utterance = AVSpeechUtterance(string: text)
        utterance.rate = AVSpeechUtteranceDefaultSpeechRate
        if let voiceID {
            utterance.voice = AVSpeechSynthesisVoice(identifier: voiceID)
        } else {
            utterance.voice = AVSpeechSynthesisVoice(language: "en-US")
        }
        synthesizer.stopSpeaking(at: .immediate)
        synthesizer.speak(utterance)
    }
}

@Observable
@MainActor
final class IntervalViewModel {
    var workSeconds: Int = 60
    var restSeconds: Int = 30
    var getReadySeconds: Int = 5
    var remainingSeconds: Int = 60
    var isRunning: Bool = false
    var phase: TimerPhase = .work
    var phaseChangeID: Int = 0
    private var needsGetReady: Bool = true

    /// The wall-clock time when the current countdown phase started ticking.
    private var phaseStartDate: Date?
    /// The number of seconds the phase had when it started (used with phaseStartDate to compute elapsed time).
    private var phaseStartSeconds: Int = 0

    // Workout tracking
    var workout: Workout?
    var currentExerciseIndex: Int = 0
    var currentSet: Int = 1

    var currentExercise: Exercise? {
        guard let workout, currentExerciseIndex < workout.exercises.count else { return nil }
        return workout.exercises[currentExerciseIndex]
    }

    var totalSets: Int {
        currentExercise?.sets ?? 1
    }

    /// Whether we've completed the entire workout
    var isWorkoutComplete: Bool = false

    var totalSecondsForPhase: Int {
        switch phase {
        case .getReady: return getReadySeconds
        case .work: return workSeconds
        case .rest: return restSeconds
        }
    }

    private let announcer = TimerAnnouncer()
    private var timerTask: Task<Void, Never>?

    var displayMinutes: Int { remainingSeconds / 60 }
    var displaySeconds: Int { remainingSeconds % 60 }

    /// Continuous progress (1.0 → 0.0) computed from real elapsed wall-clock time.
    /// When the timer is running, this interpolates smoothly between integer ticks
    /// so the ring reaches exactly 0 the instant the countdown does. When paused,
    /// it falls back to the integer `remainingSeconds`.
    func progress(at date: Date) -> Double {
        guard totalSecondsForPhase > 0 else { return 1.0 }
        if isRunning, let start = phaseStartDate, phaseStartSeconds > 0 {
            let elapsed = date.timeIntervalSince(start)
            let remaining = Double(phaseStartSeconds) - elapsed
            return min(max(remaining / Double(totalSecondsForPhase), 0), 1)
        }
        return Double(remainingSeconds) / Double(totalSecondsForPhase)
    }

    var ringColor: Color {
        switch phase {
        case .getReady: return .green
        case .work: return .blue
        case .rest: return .orange
        }
    }

    var backgroundColor: Color {
        switch phase {
        case .getReady: return .green
        case .work: return .blue
        case .rest: return .orange
        }
    }

    func loadWorkout(_ workout: Workout?) {
        stopAndReset()
        self.workout = workout
        currentExerciseIndex = 0
        currentSet = 1
        phase = .work
        remainingSeconds = workSeconds
        needsGetReady = true
        isWorkoutComplete = false
    }

    func togglePlayPause() {
        if isRunning {
            pause()
        } else {
            start()
        }
    }

    func applySettings(work: Int, rest: Int) {
        workSeconds = work
        restSeconds = rest
        phase = .work
        remainingSeconds = work
        currentExerciseIndex = 0
        currentSet = 1
        needsGetReady = true
        isWorkoutComplete = false
    }

    private func start() {
        if isWorkoutComplete {
            // Restart from beginning
            currentExerciseIndex = 0
            currentSet = 1
            needsGetReady = true
            isWorkoutComplete = false
        }
        if needsGetReady {
            phase = .getReady
            remainingSeconds = getReadySeconds
            needsGetReady = false
            announcer.announce(.getReady)
        } else if remainingSeconds == 0 {
            phase = .work
            remainingSeconds = workSeconds
            announcer.announce(.work)
        }
        isRunning = true
        phaseStartDate = Date()
        phaseStartSeconds = remainingSeconds
        timerTask = Task {
            while !Task.isCancelled && remainingSeconds > 0 {
                try? await Task.sleep(for: .seconds(1))
                guard !Task.isCancelled else { break }
                recalculateRemaining()
                // Work set announcements: halfway and last 3 seconds
                if phase == .work {
                    let halfway = workSeconds / 2
                    if remainingSeconds == halfway && halfway > 3 {
                        announcer.speak("Halfway")
                    } else if remainingSeconds == 3 {
                        announcer.speak("3")
                    } else if remainingSeconds == 2 {
                        announcer.speak("2")
                    } else if remainingSeconds == 1 {
                        announcer.speak("1")
                    }
                }
                if remainingSeconds == 0 {
                    let newExercise = advanceToNext()
                    if newExercise {
                        pause()
                        return
                    }
                }
            }
        }
    }

    /// Recalculates `remainingSeconds` from wall-clock elapsed time.
    /// This correctly handles the app being suspended in the background.
    private func recalculateRemaining() {
        guard let start = phaseStartDate else { return }
        let elapsed = Int(Date().timeIntervalSince(start))
        remainingSeconds = max(phaseStartSeconds - elapsed, 0)
    }

    /// Called when the app returns to the foreground to catch up on elapsed time.
    func handleForegroundTransition() {
        guard isRunning else { return }
        recalculateRemaining()
        // If the phase expired while backgrounded, advance through phases
        while remainingSeconds == 0 && isRunning && !isWorkoutComplete {
            let newExercise = advanceToNext()
            if newExercise {
                pause()
                return
            }
            if remainingSeconds > 0 {
                // New phase started; reset the wall-clock anchor
                phaseStartDate = Date()
                phaseStartSeconds = remainingSeconds
            }
        }
    }

    /// Advances to the next step in the workout sequence.
    /// Returns `true` if a new exercise started (caller should pause).
    @discardableResult
    private func advanceToNext(announce: Bool = true) -> Bool {
        phaseChangeID += 1
        switch phase {
        case .getReady:
            phase = .work
            remainingSeconds = workSeconds
            resetPhaseAnchor()
            if announce { announcer.announce(.work) }
            return false
        case .work:
            if currentSet < totalSets {
                phase = .rest
                remainingSeconds = restSeconds
                resetPhaseAnchor()
                if announce { announcer.announce(.rest) }
                return false
            } else if let workout, currentExerciseIndex < workout.exercises.count - 1 {
                currentExerciseIndex += 1
                currentSet = 1
                phase = .work
                remainingSeconds = workSeconds
                needsGetReady = true
                resetPhaseAnchor()
                return true
            } else {
                if announce { announcer.speak("Done") }
                isRunning = false
                isWorkoutComplete = true
                phaseStartDate = nil
                return false
            }
        case .rest:
            currentSet += 1
            phase = .work
            remainingSeconds = workSeconds
            resetPhaseAnchor()
            if announce { announcer.announce(.work) }
            return false
        }
    }

    private func resetPhaseAnchor() {
        phaseStartDate = Date()
        phaseStartSeconds = remainingSeconds
    }

    func skipNext() {
        let wasRunning = isRunning
        timerTask?.cancel()
        timerTask = nil
        isRunning = false
        phaseChangeID += 1

        if phase == .getReady {
            phase = .work
            remainingSeconds = workSeconds
            resetPhaseAnchor()
            if wasRunning { announcer.announce(.work) }
        } else if phase == .work && currentSet < totalSets {
            phase = .rest
            remainingSeconds = restSeconds
            resetPhaseAnchor()
            if wasRunning { announcer.announce(.rest) }
        } else if phase == .rest {
            currentSet += 1
            phase = .work
            remainingSeconds = workSeconds
            resetPhaseAnchor()
            if wasRunning { announcer.announce(.work) }
        } else if let workout, currentExerciseIndex < workout.exercises.count - 1 {
            currentExerciseIndex += 1
            currentSet = 1
            phase = .work
            remainingSeconds = workSeconds
            needsGetReady = true
            resetPhaseAnchor()
        } else {
            isWorkoutComplete = true
            phaseStartDate = nil
            return
        }

        isWorkoutComplete = false
        if wasRunning { start() }
    }

    func jumpToExercise(_ index: Int) {
        guard let workout, index >= 0, index < workout.exercises.count,
              index != currentExerciseIndex else { return }
        timerTask?.cancel()
        timerTask = nil
        isRunning = false
        phaseChangeID += 1

        currentExerciseIndex = index
        currentSet = 1
        phase = .work
        remainingSeconds = workSeconds
        needsGetReady = true
        isWorkoutComplete = false
        resetPhaseAnchor()
    }

    func skipPrevious() {
        timerTask?.cancel()
        timerTask = nil
        phaseChangeID += 1

        if phase == .rest {
            phase = .work
            remainingSeconds = workSeconds
        } else if phase == .work && currentSet > 1 {
            currentSet -= 1
            phase = .rest
            remainingSeconds = restSeconds
        } else if phase == .work && currentExerciseIndex > 0 {
            // Go to previous exercise
            currentExerciseIndex -= 1
            currentSet = totalSets
            phase = .work
            remainingSeconds = workSeconds
            needsGetReady = true
        } else if phase == .getReady && currentExerciseIndex > 0 {
            // Go to previous exercise
            currentExerciseIndex -= 1
            currentSet = totalSets
            phase = .work
            remainingSeconds = workSeconds
            needsGetReady = true
        } else {
            // Already at the very beginning, reset
            phase = .work
            remainingSeconds = workSeconds
            needsGetReady = true
        }
        isWorkoutComplete = false
        if isRunning { start() }
    }

    private func pause() {
        isRunning = false
        timerTask?.cancel()
        timerTask = nil
        phaseStartDate = nil
    }

    private func stopAndReset() {
        pause()
        phase = .work
        remainingSeconds = workSeconds
        needsGetReady = true
        isWorkoutComplete = false
    }

    static func formatted(_ seconds: Int) -> String {
        String(format: "%d:%02d", seconds / 60, seconds % 60)
    }
}

struct TimerStepperRow: View {
    let label: String
    @Binding var seconds: Int
    let step: Int = 5
    let minimum: Int = 5

    var body: some View {
        HStack {
            Text(label)
                .font(.headline)

            Spacer()

            Button {
                seconds = max(seconds - step, minimum)
            } label: {
                Image(systemName: "minus.circle.fill")
                    .font(.title2)
                    .foregroundStyle(.blue)
            }
            .buttonStyle(.plain)
            .disabled(seconds <= minimum)

            Text(IntervalViewModel.formatted(seconds))
                .font(.system(.title3, design: .rounded))
                .monospacedDigit()
                .frame(minWidth: 52)
                .multilineTextAlignment(.center)

            Button {
                seconds += step
            } label: {
                Image(systemName: "plus.circle.fill")
                    .font(.title2)
                    .foregroundStyle(.blue)
            }
            .buttonStyle(.plain)
        }
        .padding(.vertical, 4)
    }
}

struct TimerEditView: View {
    var viewModel: IntervalViewModel
    @Environment(\.dismiss) private var dismiss

    @State private var workSeconds: Int
    @State private var restSeconds: Int

    init(viewModel: IntervalViewModel) {
        self.viewModel = viewModel
        _workSeconds = State(initialValue: viewModel.workSeconds)
        _restSeconds = State(initialValue: viewModel.restSeconds)
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("Work Time") {
                    TimerStepperRow(label: "Work", seconds: $workSeconds)
                }
                Section("Rest Time") {
                    TimerStepperRow(label: "Rest", seconds: $restSeconds)
                }
            }
            .navigationTitle("Edit Timer")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        viewModel.applySettings(work: workSeconds, rest: restSeconds)
                        dismiss()
                    }
                }
            }
        }
    }
}

// MARK: - ExerciseCarousel

struct ExerciseCarousel: View {
    let exercises: [Exercise]
    let currentIndex: Int
    let onIndexChanged: (Int) -> Void
    let onTapExercise: (Exercise) -> Void
    let onEditExercise: () -> Void

    @State private var dragOffset: CGFloat = 0
    @State private var displayedIndex: Int
    @GestureState private var isDragging = false

    init(exercises: [Exercise], currentIndex: Int, onIndexChanged: @escaping (Int) -> Void, onTapExercise: @escaping (Exercise) -> Void, onEditExercise: @escaping () -> Void) {
        self.exercises = exercises
        self.currentIndex = currentIndex
        self.onIndexChanged = onIndexChanged
        self.onTapExercise = onTapExercise
        self.onEditExercise = onEditExercise
        self._displayedIndex = State(initialValue: currentIndex)
    }

    private let cardSpacing: CGFloat = 12
    private let peekAmount: CGFloat = 16

    var body: some View {
        GeometryReader { geo in
            let cardWidth = geo.size.width - peekAmount * 2
            let totalCardWidth = cardWidth + cardSpacing

            HStack(spacing: cardSpacing) {
                ForEach(Array(exercises.enumerated()), id: \.element.id) { index, exercise in
                    ExerciseCardCompact(exercise: exercise, onEdit: {
                        onEditExercise()
                    })
                    .frame(width: cardWidth)
                    .contentShape(Rectangle())
                    .onTapGesture {
                        onTapExercise(exercise)
                    }
                    .scaleEffect(index == displayedIndex ? 1.0 : 0.95)
                    .opacity(index == displayedIndex ? 1.0 : 0.5)
                }
            }
            .offset(x: -CGFloat(displayedIndex) * totalCardWidth + dragOffset + peekAmount)
            .animation(.spring(response: 0.35, dampingFraction: 0.8), value: displayedIndex)
            .animation(.spring(response: 0.35, dampingFraction: 0.8), value: dragOffset)
            .gesture(
                DragGesture()
                    .updating($isDragging) { _, state, _ in
                        state = true
                    }
                    .onChanged { value in
                        dragOffset = value.translation.width
                    }
                    .onEnded { value in
                        let threshold = totalCardWidth * 0.3
                        var newIndex = displayedIndex

                        if value.translation.width < -threshold || value.predictedEndTranslation.width < -totalCardWidth * 0.5 {
                            newIndex = min(displayedIndex + 1, exercises.count - 1)
                        } else if value.translation.width > threshold || value.predictedEndTranslation.width > totalCardWidth * 0.5 {
                            newIndex = max(displayedIndex - 1, 0)
                        }

                        dragOffset = 0
                        if newIndex != displayedIndex {
                            displayedIndex = newIndex
                            onIndexChanged(newIndex)
                        }
                    }
            )
        }
        .frame(height: 90)
        .contentShape(Rectangle())
        .onChange(of: currentIndex) { _, newValue in
            if newValue != displayedIndex {
                displayedIndex = newValue
            }
        }
    }
}

struct IntervalView: View {
    @AppStorage("workouts") private var workoutsData = Data()
    @Environment(\.scenePhase) private var scenePhase
    @State private var viewModel = IntervalViewModel()
    @State private var showingEdit = false
    @State private var showingExerciseEdit = false
    @State private var navigationPath = NavigationPath()
    @State private var selectedWorkoutID: UUID?
    @State private var wasRunningBeforeEdit = false
    @State private var wasRunningBeforeDetail = false

    private var workouts: [Workout] {
        (try? JSONDecoder().decode([Workout].self, from: workoutsData)) ?? []
    }

    private func saveExercise(_ exercise: Exercise) {
        var allWorkouts = workouts
        if let wi = allWorkouts.firstIndex(where: { $0.id == selectedWorkoutID }),
           let ei = allWorkouts[wi].exercises.firstIndex(where: { $0.id == exercise.id }) {
            allWorkouts[wi].exercises[ei] = exercise
            if let encoded = try? JSONEncoder().encode(allWorkouts) {
                workoutsData = encoded
            }
        }
    }

    var body: some View {
        NavigationStack(path: $navigationPath) {
            ZStack {
                (selectedWorkoutID != nil ? viewModel.backgroundColor.opacity(0.15) : Color(.systemBackground))
                    .animation(.easeInOut, value: viewModel.phase)
                    .ignoresSafeArea()

                VStack(spacing: 32) {
                    // Workout + exercise group
                    VStack(spacing: 12) {
                        Menu {
                            Button("None") {
                                selectedWorkoutID = nil
                                viewModel.loadWorkout(nil)
                            }
                            ForEach(workouts) { workout in
                                Button(workout.name) {
                                    selectedWorkoutID = workout.id
                                    viewModel.loadWorkout(workout)
                                }
                            }
                        } label: {
                            HStack {
                                Text(workouts.first { $0.id == selectedWorkoutID }?.name ?? "Select Workout")
                                    .font(.headline)
                                Image(systemName: "chevron.down")
                                    .font(.caption.weight(.semibold))
                            }
                            .padding(.horizontal, 16)
                            .padding(.vertical, 10)
                            .if_iOS26GlassEffect(in: Capsule())
                        }
                        .foregroundStyle(.primary)

                        if let workout = viewModel.workout, !workout.exercises.isEmpty {
                            ExerciseCarousel(
                                exercises: workout.exercises,
                                currentIndex: viewModel.currentExerciseIndex,
                                onIndexChanged: { newIndex in
                                    viewModel.jumpToExercise(newIndex)
                                },
                                onTapExercise: { exercise in
                                    wasRunningBeforeDetail = viewModel.isRunning
                                    if viewModel.isRunning {
                                        viewModel.togglePlayPause()
                                    }
                                    navigationPath.append(exercise)
                                },
                                onEditExercise: {
                                    wasRunningBeforeEdit = viewModel.isRunning
                                    if viewModel.isRunning {
                                        viewModel.togglePlayPause()
                                    }
                                    showingExerciseEdit = true
                                }
                            )
                            .padding(.horizontal, -16)
                        }
                    }

                    if selectedWorkoutID != nil {
                        // Countdown ring + phase label
                        VStack(spacing: 12) {
                            ZStack {
                                Circle()
                                    .stroke(viewModel.ringColor.opacity(0.12), lineWidth: 12)

                                TimelineView(.animation(minimumInterval: 1.0 / 60.0, paused: !viewModel.isRunning)) { context in
                                    Circle()
                                        .trim(from: 0, to: viewModel.progress(at: context.date))
                                        .stroke(
                                            viewModel.ringColor,
                                            style: StrokeStyle(lineWidth: 12, lineCap: .round)
                                        )
                                        .rotationEffect(.degrees(-90))
                                        .scaleEffect(x: -1, y: 1)
                                }

                                VStack(spacing: 4) {
                                    Text({
                                        switch viewModel.phase {
                                        case .getReady: return "Get Ready"
                                        case .work: return "Work"
                                        case .rest: return "Rest"
                                        }
                                    }())
                                        .font(.subheadline.weight(.semibold))
                                        .foregroundStyle(viewModel.ringColor)

                                    Text(String(format: "%d:%02d", viewModel.displayMinutes, viewModel.displaySeconds))
                                        .font(.system(size: 64, weight: .light, design: .rounded))
                                        .monospacedDigit()
                                        .contentTransition(.numericText())
                                        .animation(.default, value: viewModel.remainingSeconds)

                                    if viewModel.workout != nil {
                                        Text("Set \(viewModel.currentSet) of \(viewModel.totalSets)")
                                            .font(.subheadline)
                                            .foregroundStyle(.secondary)
                                    }
                                }
                                .animation(.default, value: viewModel.phase)
                                .animation(.default, value: viewModel.currentSet)
                            }
                            .animation(.default, value: viewModel.phase)
                            .frame(width: 240, height: 240)
                        }

                        // Transport controls
                        HStack(spacing: 32) {
                            Button {
                                viewModel.skipPrevious()
                            } label: {
                                Image(systemName: "backward.end")
                                    .font(.title2)
                                    .frame(width: 52, height: 52)
                                    .background(Color(.systemGray5), in: Circle())
                                    .foregroundStyle(.primary)
                            }
                            .accessibilityLabel("Previous")

                            Button {
                                viewModel.togglePlayPause()
                            } label: {
                                Image(systemName: viewModel.isRunning ? "pause.fill" : "play.fill")
                                    .font(.title)
                                    .contentTransition(.identity)
                                    .frame(width: 72, height: 72)
                                    .background(.blue, in: Circle())
                                    .foregroundStyle(.white)
                            }
                            .accessibilityLabel(viewModel.isRunning ? "Pause" : "Play")

                            Button {
                                viewModel.skipNext()
                            } label: {
                                Image(systemName: "forward.end")
                                    .font(.title2)
                                    .frame(width: 52, height: 52)
                                    .background(Color(.systemGray5), in: Circle())
                                    .foregroundStyle(.primary)
                            }
                            .accessibilityLabel("Next")
                        }
                    } else {
                        Spacer()
                        Text("No workout selected")
                            .font(.title3)
                            .foregroundStyle(.secondary)
                        Spacer()
                    }

                    Spacer()
                }
                .padding(.horizontal)
                .padding(.top, 16)
            }
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Edit") {
                        showingEdit = true
                    }
                }
            }
            .onAppear {
                if selectedWorkoutID == nil, let first = workouts.first {
                    selectedWorkoutID = first.id
                    viewModel.loadWorkout(first)
                }
            }
            .onChange(of: scenePhase) { _, newPhase in
                if newPhase == .active {
                    viewModel.handleForegroundTransition()
                }
            }
            .fullScreenCover(isPresented: $showingEdit) {
                TimerEditView(viewModel: viewModel)
            }
            .navigationDestination(for: Exercise.self) { exercise in
                ExerciseDetailView(exercise: exercise, onSave: { updated in
                    saveExercise(updated)
                    viewModel.workout?.exercises[viewModel.currentExerciseIndex] = updated
                })
            }
            .onChange(of: navigationPath.count) { oldCount, newCount in
                if newCount < oldCount && wasRunningBeforeDetail {
                    viewModel.togglePlayPause()
                    wasRunningBeforeDetail = false
                }
            }
            .sheet(isPresented: $showingExerciseEdit, onDismiss: {
                if wasRunningBeforeEdit {
                    viewModel.togglePlayPause()
                }
            }) {
                if let exercise = viewModel.currentExercise {
                    ExerciseEditView(exercise: exercise) { updated in
                        saveExercise(updated)
                        viewModel.workout?.exercises[viewModel.currentExerciseIndex] = updated
                    }
                }
            }
        }
    }
}

#Preview {
    IntervalView()
}
