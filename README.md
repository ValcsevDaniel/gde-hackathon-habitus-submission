# Habitus

**Habitus** is an AI-first health logging and insights companion, designed to effortlessly turn your daily inputs (voice, text, photo) into structured, actionable medical data.

---

## 📸 Screenshots

*A look at the core features and intuitive design of Habitus.*

| Voice-First Logging (Pulse) | Active Recording | AI-Generated SOAP Notes |
|:---:|:---:|:---:|
| <img src="examples/pulse_tab_screenshot.png" width="250" alt="Pulse Tab" /> | <img src="examples/pulse_listening.png" width="250" alt="Pulse Listening" /> | <img src="examples/session_summaries.png" width="250" alt="SOAP Notes" /> |

| Insights & Charts | Conversational AI Agent | Exportable PDF Summaries |
|:---:|:---:|:---:|
| <img src="examples/insights_chart.png" width="250" alt="Insights Charts" /> | <img src="examples/insights_agent_in_action.png" width="250" alt="AI Agent in Action" /> | <img src="examples/exported_pdf_summary.png" width="250" alt="Exported PDF" /> |

---

## ✨ Features

Habitus is composed of 4 main sections (tabs) that guide the user through capturing data, analyzing it, and learning from it:

### 1. Pulse (Home)
The primary entry point of the app. It encourages **voice-first logging**, but also accepts text and photos. You simply speak about how you feel, what you ate, or if you worked out, and Habitus handles the rest.
- **Voice / Text / Photo logging.**
- Immediate feedback using AI transcription.

### 2. SOAP (Review)
Automatically structured clinical notes generated from your unstructured logs.
- **S**ubjective (what you said).
- **O**bjective (extracted metrics: e.g. sleep duration, heart rate, nutrition facts).
- **A**ssessment (AI's brief summary).
- **P**lan (Actionable suggestions).

### 3. Insights (Analytics)
Where your health data comes to life.
- **Rich Charts:** Interactive charts for Mood, Sleep, Weight, Nutrition, and more.
- **AI Health Companion:** A conversational AI that can analyze your recorded health patterns and answer targeted questions (e.g., *"Why do I keep getting headaches?"*).

### 4. Shield (Privacy)
A dedicated space emphasizing that health data is extremely sensitive. Offers settings for data retention, clearing history, and exporting data to a secure PDF report for your physician.

---

## 🛠 Tech Stack
- **Frontend**: SwiftUI (iOS 16+), modern Apple Human Interface Guidelines.
- **Backend / Services**: 
  - Local SQLite database (`DatabaseManager`) for zero-latency, secure data storage.
  - Azure Cognitive Services for highly accurate Voice-to-Text transcription.
  - Azure OpenAI (GPT-4) for entity extraction and complex query answering.
- **Charts**: Swift Charts.

---

## 🚀 Setup & Local Development

1. **Clone the repo**
   ```bash
   git clone https://github.com/ValcsevDaniel/gde-hackathon-habitus.git
   cd gde-hackathon-habitus
   ```

2. **Configure Secrets**
   The project uses external LLMs and transcription services. You need to provide your own API keys.
   - Locate `Habitus/Secrets.template.plist`.
   - Copy it and rename it to `Habitus/Secrets.plist`.
   - Open `Habitus/Secrets.plist` and fill in your keys:
     - `whisperKey` & `whisperEndpoint`
     - `openAIKey` & `openAIEndpoint`

3. **Demo Data**
   If you wish to test the charts easily:
   - Run the app once in the Simulator.
   - Run the Python script to seed demo data:
     ```bash
     python3 scripts/seed_demo_data.py
     ```

4. **Run**
   Open `Habitus.xcodeproj` in Xcode and hit **Play (Cmd+R)** to build and run on your selected Simulator or Device.

---

