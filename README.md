# 🎮 QuestLift: Level Up Your Life

**QuestLift** is a high-fidelity, futuristic productivity RPG (Role-Playing Game) built with Flutter. It transforms mundane daily tasks into "Epic Quests," helping users conquer procrastination through gamification, AI-driven roadmaps, and hardcore focus protocols.

---

## 🚀 Vision
In the QuestLift "Nexus," every real-world action contributes to your digital character's growth. By merging productivity tools with RPG mechanics, the app creates a dopamine loop that rewards discipline, consistency, and skill-building.

---

## 🛠 Features

### 1. 🧠 AI Quest Master
Powered by **Google Gemini (1.5 Flash)**, the Quest Master acts as your personal mentor.
*   **Aim to Quest Conversion**: Tell the AI your long-term goal (e.g., "I want to be a Software Engineer"), and it generates a tactical roadmap of actionable quests.
*   **Motivational Interaction**: Conversational AI that encourages you using a "Gaming Mentor" persona.

### 2. 🛡️ Focus Protocol (Focus Mode)
A robust distraction-blocking system to ensure "Deep Work."
*   **App Blocking**: Uses a foreground service to monitor and restrict access to distracting apps (social media, games) during a session.
*   **Hardcore Mode**: If enabled, the app prevents you from aborting the mission or exiting the screen until the timer hits zero.
*   **PIP Study Mode**: Watch educational YouTube videos in a Picture-in-Picture window while the focus timer is active.

### 3. 📍 Geo-Link Missions
Location-based questing using the device's GPS.
*   **Arrival Verification**: Quests that only trigger or complete when you physically reach a specific location (e.g., "Go to the Library").
*   **Admin Geofencing**: Admins can deploy global missions to a specific coordinate for an entire batch.

### 4. 💻 LeetCode Sync
Integrated support for developers.
*   **Coding Quests**: Assign quests linked to specific LeetCode problem URLs.
*   **Difficulty-Based XP**: Earn scaled XP (Easy: 100, Medium: 250, Hard: 600) based on the problem's challenge level.

### 5. 👑 Admin Command Center
A powerful dashboard for "Guild Commanders" (Teachers, Managers, or Mentors).
*   **Guild Management**: Create and manage Batches (sections/classes).
*   **Global Deployment**: Broadcast missions to every member of the guild or specific batches simultaneously.
*   **Remote Protocol**: Admins can remotely activate "Focus Mode" on a student's device.
*   **App Blacklist**: Set organization-wide app restrictions.

### 6. 📈 RPG Progression System
*   **XP & Leveling**: Earn Experience Points (XP) to level up your "Player Class" (Academician, Athlete, or Industrialist).
*   **Ranks**: Progress from Alpha to Elite ranks as you complete more missions.
*   **Continuity Calendar**: A visual heat-map of your daily activity and quest success.

---

## 📊 System Architecture

### Use Case Diagram
================================================================================
                           QUESTLIFT: USE CASE DIAGRAM
================================================================================

       [ ADMIN / FACULTY ]                        [ MEMBER / STUDENT ]
              |                                            |
              |                                            |
     (1) OVERSEE GUILD <---------------------------> (A) JOIN MISSION
              |                                            |
     (2) MANAGE BATCHES                               (B) ACCESS SELF-QUESTS
              |                                            |
     (3) CONFIGURE BLOCKLIST <---------------------> (C) SELECT DISTRACTIONS
              |                                            |
     (4) ENFORCE REMOTE LOCK (IF AT GUILD) --------> (D) ENTER FOCUS MODE 
              |         [Includes PopScope & Back Button Disable]   |
              |                                            |
     (5) TRIGGER 'MEETING MODE' -------------------> (E) SYSTEM-WIDE LOCKDOWN
              |         [Blocks ALL Apps Globally]                  |
              |                                            |
     (6) ANALYZE MEMBER INSIGHTS <------------------ (F) UPDATE PROGRESS (XP)
              |         [7/30 Day Reports & Task Logs]             |
              |                                            |
     (7) VERIFY SECURITY LOGS ---------------------> (G) CLOUD BACKUP (DRIVE)
                                                        [chat_history.json]

================================================================================
                               LEGEND & LOGIC
================================================================================
* (4) LOCK LOGIC: Admin Command -> Geofence Check (SAGE Univ) -> Lock Enforced.
* (5) MEETING MODE: Total Lockdown protocol; overrides all user settings.
* (6) INSIGHTS: Admin views Level, XP, and Timestamped Mission Logs.
* (G) PRIVACY: User data backed up to hidden Google Drive 'appDataFolder'.
================================================================================

graph TD
    A[Admin Trigger: Lock/Meeting Mode] --> B{Geofence Check}
    B -- User Not at SAGE Univ --> C[Command Ignored]
    B -- User at SAGE Univ --> D[Update Firestore: isRemoteLocked]
    D --> E[Member App: Listen to Stream]
    E --> F[Disable Back Button/PopScope]
    F --> G[Block Apps Based on Mode]
    G --> H[Update Task Status & XP on Completion]
    H --> I[Admin Views Reports & Logs]
```

### Application Flowchart

[ START: ADMIN COMMAND ]
                  |
                  v
       +--------------------------+
       | Admin selects Batch/User |
       | (Lock or Meeting Mode)   |
       +--------------------------+
                  |
                  v
       +--------------------------+
       |    GEOFENCE VALIDATION   |
       | Is User at SAGE Univ?    |
       +-----------+--------------+
                   |
         +---------+---------+
         |                   |
      [ NO ]              [ YES ]
         |                   |
         v                   v
+----------------+  +--------------------------+
| SKIP COMMAND   |  | UPDATE FIRESTORE:        |
| (Keep Unlocked)|  | isRemoteLocked = true    |
+----------------+  +------------+-------------+
                                 |
                                 v
                    +--------------------------+
                    |   MEMBER APP LISTENER    |
                    | (Real-time Sync Active)  |
                    +------------+-------------+
                                 |
                                 v
                    +--------------------------+
                    |   APPLY ENFORCEMENT      |
                    | 1. Disable PopScope/Back  |
                    | 2. Hide Abort/Exit Button |
                    +------------+-------------+
                                 |
            +--------------------+--------------------+
            |                                         |
     [ FOCUS MODE ]                            [ MEETING MODE ]
            |                                         |
+-----------v------------+               +------------v------------+
| Block Selected Apps    |   | Block ALL Apps Globally |
| (Distraction List)     |               | (Total Device Lock)     |
+-----------+------------+               +------------+------------+
            |                                         |
            +--------------------+--------------------+
                                 |
                                 v
                    +--------------------------+
                    |   QUEST COMPLETION       |
                    | 1. Grant XP & Levels     |
                    | 2. Save Timestamped Log   |
                    +--------------------------+
                                 |
                                 v
                    +--------------------------+
                    |    ADMIN DASHBOARD       |
                    | (View Member Insights)   |
                    +--------------------------+
                                 |
                                [ END ]

---

## ⚙️ Setup & Installation

### Prerequisites
*   [Flutter SDK](https://docs.flutter.dev/get-started/install) (Latest Stable)
*   [Firebase Account](https://firebase.google.com/)
*   [Google AI Studio API Key](https://aistudio.google.com/) (For Gemini)

### Step 1: Clone the Repository
```bash
git clone https://github.com/raju-raushan/quest_lift.git
cd quest_lift
```

### Step 2: Firebase Configuration
1.  Create a new project in the [Firebase Console](https://console.firebase.google.com/).
2.  Enable **Email/Password** and **Google Sign-In** in Authentication.
3.  Enable **Cloud Firestore** and **Storage**.
4.  Run the FlutterFire CLI to configure your platforms:
    ```bash
    flutterfire configure
    ```

### Step 3: API Key Configuration
Create a `.env` file in the root or use `--dart-define` to provide your Gemini API Key:
```bash
flutter run --dart-define=API_KEY=YOUR_GEMINI_KEY_HERE
```

### Step 4: Install Dependencies
```bash
flutter pub get
```

### Step 5: Run the App
```bash
flutter run
```

---

## 📱 Platform Support
*   **Android**: Fully Supported (Focus Mode requires Usage Access & Overlay permissions).
*   **iOS**: Supported (Focus Mode functionality limited by iOS sandboxing).
*   **Web/Desktop**: Experimental (Core UI and Admin features only).

---

## 🛡️ License
Built as a Minor Project for 6th Semester. All rights reserved.
