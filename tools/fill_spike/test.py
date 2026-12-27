"""Throwaway spike: can a small local model turn Bolo tile words into a sentence?
Usage: python3 test.py <port> <label>   (llama-server must be up on <port>)"""
import json, sys, time, urllib.request

PORT, LABEL = sys.argv[1], sys.argv[2]

SYSTEM = ("A child taps picture-board words. Turn the words into one short, natural "
          "sentence in {lang}. Keep every word's meaning. Add only small grammar words. "
          "Do not add new ideas. Reply with the sentence only.")

SHOTS = {
    "English": [("I want drink juice", "I want to drink juice."),
                ("you happy", "You are happy."),
                ("where ball", "Where is the ball?")],
    "Urdu": [("میں چاہیے پانی", "مجھے پانی چاہیے۔"),
             ("آپ خوش", "آپ خوش ہیں۔"),
             ("کہاں گیند", "گیند کہاں ہے؟")],
    "Arabic": [("أنا أريد شرب عصير", "أنا أريد أن أشرب عصيرًا."),
               ("أنت سعيد", "أنت سعيد."),
               ("أين كرة", "أين الكرة؟")],
}

# (tile words exactly as the board labels them, a good answer)
CASES = {
    "English": [
        ("I want go park", "I want to go to the park."),
        ("I hungry", "I am hungry."),
        ("where mom", "Where is mom?"),
        ("I not want milk", "I do not want milk."),
        ("open bottle", "Open the bottle."),
        ("I want eat apple", "I want to eat an apple."),
        ("I like play ball", "I like to play ball."),
        ("more water", "More water."),
        ("he tired", "He is tired."),
        ("I want go toilet", "I want to go to the toilet."),
    ],
    "Urdu": [
        ("میں چاہیے جانا پارک", "مجھے پارک جانا ہے۔"),
        ("میں بھوک لگی ہے", "مجھے بھوک لگی ہے۔"),
        ("کہاں امی", "امی کہاں ہیں؟"),
        ("میں نہیں چاہیے دودھ", "مجھے دودھ نہیں چاہیے۔"),
        ("کھولو بوتل", "بوتل کھولو۔"),
        ("میں چاہیے کھانا سیب", "مجھے سیب کھانا ہے۔"),
        ("میں پسند کھیلنا گیند", "مجھے گیند کھیلنا پسند ہے۔"),
        ("اور پانی", "اور پانی۔"),
        ("وہ تھکن ہو رہی ہے", "اسے تھکن ہو رہی ہے۔"),
        ("میں چاہیے جانا ٹوائلٹ", "مجھے ٹوائلٹ جانا ہے۔"),
    ],
    "Arabic": [
        ("أنا أريد أذهب الحديقة", "أنا أريد أن أذهب إلى الحديقة."),
        ("أنا جوعان", "أنا جوعان."),
        ("أين ماما", "أين ماما؟"),
        ("أنا مو أريد حليب", "أنا لا أريد حليب."),
        ("افتح قارورة", "افتح القارورة."),
        ("أنا أريد أكل تفاح", "أنا أريد أن آكل تفاحًا."),
        ("أنا أحب لعب كرة", "أنا أحب لعب الكرة."),
        ("المزيد ماء", "المزيد من الماء."),
        ("هو تعبان", "هو تعبان."),
        ("أنا أريد أذهب الحمام", "أنا أريد أن أذهب إلى الحمام."),
    ],
}


def ask(lang, words):
    msgs = [{"role": "system", "content": SYSTEM.format(lang=lang)}]
    for q, a in SHOTS[lang]:
        msgs += [{"role": "user", "content": q}, {"role": "assistant", "content": a}]
    msgs.append({"role": "user", "content": words})
    body = json.dumps({"messages": msgs, "temperature": 0, "max_tokens": 48}).encode()
    req = urllib.request.Request(f"http://127.0.0.1:{PORT}/v1/chat/completions", body,
                                 {"Content-Type": "application/json"})
    t = time.time()
    out = json.load(urllib.request.urlopen(req, timeout=120))
    return out["choices"][0]["message"]["content"].strip().replace("\n", " / "), time.time() - t


print(f"===== {LABEL} =====")
for lang, cases in CASES.items():
    print(f"--- {lang}")
    for words, want in cases:
        got, secs = ask(lang, words)
        print(f"  tiles: {words}\n   want: {want}\n    got: {got}   ({secs:.1f}s)")
