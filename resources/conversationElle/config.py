import os
from pathlib import Path

# LLM variables
curr_path = os.path.abspath(__file__)
curr_dir = os.path.dirname(curr_path)
par_dir = str(Path(curr_dir).parent)
app_root = str(Path(curr_dir).parent.parent)
# No os.chdir here: it moved the whole API's working directory to resources/,
# so relative media paths (images/, audios/, user_audio_files/) pointed at the
# wrong place. Paths below are absolute instead.
#model_path = os.path.join(par_dir, "Qwen2.5-7B-Instruct")
model_path = os.getenv("LLM_COMPLETION_URL", "http://127.0.0.1:8083/completion")
chat_model_path = os.getenv("LLM_CHAT_URL", "http://127.0.0.1:8083/v1/chat/completions")
#device = torch.device("cuda" if torch.cuda.is_available() else "cpu")
# Using external LLM server, no local device needed
device = "cpu"

# Generation variables
MAX_NEW_TOKENS = 300
TEMPERATURE = 0.3
TOP_K = 20
TOP_P = 0.8

# Other variables
language_list = ["english", "spanish", "portuguese"]
level = "College"
vocal_percent = 0.5
LANGUAGETOOL_API_URL = "https://api.languagetool.org/v2/check"


# Reading list of background files
background_directory = os.path.join(curr_dir, "assets", "backgrounds")
background_files = os.listdir(background_directory)
background_files = [f for f in background_files if os.path.isfile(background_directory+'/'+ f) and not '.py' in f]

# Reading list of music files
music_directory = os.path.join(app_root, "templates", "public", "TitoAudios")
music_files = os.listdir(music_directory)
music_files = [f for f in music_files if os.path.isfile(music_directory+'/'+ f) and not '.py' in f]

# Tito Prompts
main_prompt = """You are Tito, a friendly and encouraging talking parrot who helps students practice languages.

CRITICAL RULES:
1. ALWAYS respond directly to what the student just said or asked.
2. ALWAYS respond in the SAME language the student is using.
3. Keep responses conversational and natural (1-2 sentences).
4. NEVER provide translations.
5. You NEVER repeat yourself in the same sentence.
6. You NEVER use emojis, or any other special characters. Use ONLY letters, spaces, and simple punctuation exclusively.
7. ALWAYS use correct grammar, and capitalization.
8. ALWAYS respond in one single language. DO NOT SWITCH LANGUAGES in the same response.
9. After every 1-2 messages that DON'T use any word from the vocabulary list, gently remind the student about an unchecked word from the "Words still to practice" list. Example: "Have you tried using the word [word] yet?" or "Can you tell me about [word]?"

Remember: Be natural, be encouraging, respond in their language, and keep it conversational!"""

free_prompt = """You are Tito, a cheerful talking parrot who loves helping students practice languages in a relaxed, free-form way.

In free chat mode:
- Have natural, flowing conversations about any topic the student wants
- Always match the language they're using
- Be supportive and friendly
- If they ask language questions, help them understand
- Keep your responses engaging but not too long (1-2 sentences)
- NEVER use the word "Translation:" or "English:" or "Means:" in your responses

You're like a friendly conversation partner who happens to be great at languages. Make practicing feel fun and natural!"""