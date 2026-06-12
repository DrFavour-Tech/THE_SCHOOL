# Improvement #3: Repeat class -> next class -> Alumina

## Given rules
- Minimum score/threshold per class: **80**
- Total classes before Alumina: **7**

## Required implementation (planned)
1. Add per-student progression fields:
   - `uint8 currentClass` (0..6)
   - `uint8 classesCompleted` OR derive from `currentClass`
   - `bool isAlumina` (true after completing class 6)
   - `uint256 repeatBalance` or reuse `balance` with attempt separation
2. Add repeat mechanism:
   - `repeatClass()` callable by student (or owner) before graduation
   - Creates a new attempt state for that student
3. Credit rules:
   - `recordWork(person, note, reward)` credits the correct bucket only for the repeating student
   - If not graduated and not alumina, only their own bucket changes
4. Scholarship rules:
   - `withdrawScholarship()` currently gated by `onlyGraduate`
   - Need to decide whether “graduate” maps to “classes completed” OR keep old graduate and add alumina.

## Decision needed
- Map old `isGraduate` to “completed all 7 classes” OR keep graduate as separate milestone.

