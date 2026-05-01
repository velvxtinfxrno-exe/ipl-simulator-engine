import firebase_admin
from firebase_admin import credentials, firestore
import re
import random
from pypdf import PdfReader # <-- The new tool!

# 1. Connect to Firebase
print("Connecting to Firebase...")
cred = credentials.Certificate("serviceAccountKey.json")
if not firebase_admin._apps:
    firebase_admin.initialize_app(cred)
db = firestore.client()

file_path = "BOWLING MASTER DATABASE UPDATED.pdf"
success_count = 0

# 🤖 THE AI NAME FIXER
AI_NAME_FIXER = {
    "Abhinandan Sing": "Abhinandan Singh",
    "Abhishek Sharm": "Abhishek Sharma",
    "Aman Hakim Kha": "Aman Hakim Khan",
    "Ashutosh Sharm": "Ashutosh Sharma",
    "Azmatullah Oma": "Azmatullah Omarzai",
    "Bhuvneshwar Ku": "Bhuvneshwar Kumar",
    "Blessing Muzara": "Blessing Muzarabani",
    "Darshan Nalkand": "Darshan Nalkande",
    "Deependra Sing": "Deependra Singh",
    "Dushmantha Cha": "Dushmantha Chameera",
    "Emanjot Singh C": "Emanjot Singh Chahal",
    "Fazalhaq Farooq": "Fazalhaq Farooqi",
    "Gurjapneet Sing": "Gurjapneet Singh",
    "Jagadeesha Suc": "Jagadeesha Suchith",
    "Jason Behrendo": "Jason Behrendorff",
    "K Nitish Kumar R": "K Nitish Kumar Reddy",
    "Kamlesh Nagark": "Kamlesh Nagarkoti",
    "L Manvanth Kum": "L Manvanth Kumar",
    "Lone Nasir Muza": "Lone Nasir Muzaffar",
    "M Hemanth Red": "M Hemanth Reddy",
    "M Shahrukh Kha": "M Shahrukh Khan",
    "Maheesh Theek": "Maheesh Theekshana",
    "Maheesh Theeks": "Maheesh Theekshana",
    "Matheesha Path": "Matheesha Pathirana",
    "Matheesa Pathir": "Matheesha Pathirana",
    "Mayank Markand": "Mayank Markande",
    "Michael Bracewe": "Michael Bracewell",
    "Mohammed Sha": "Mohammed Shami",
    "Mohammed Sira": "Mohammed Siraj",
    "Mujeeb Ur Rahm": "Mujeeb Ur Rahman",
    "Mukesh Choudh": "Mukesh Choudhary",
    "Mustafizur Rahm": "Mustafizur Rahman",
    "Nuwan Thushar": "Nuwan Thushara",
    "Prashant Solank": "Prashant Solanki",
    "Rajvardhan Hang": "Rajvardhan Hangargekar",
    "Ramandeep Sing": "Ramandeep Singh",
    "Romario Shephe": "Romario Shepherd",
    "Spencer Johnso": "Spencer Johnson",
    "Suryansh Shedg": "Suryansh Shedge",
    "Suyash Prabhud": "Suyash Prabhudessai",
    "Tanay Thyagaraj": "Tanay Thyagarajan",
    "Tanzim Hasan S": "Tanzim Hasan Sakib",
    "Tushar Deshpan": "Tushar Deshpande",
    "Varun Chakravar": "Varun Chakaravarthy",
    "Vijaykumar Vysh": "Vijaykumar Vyshak",
    "Wahidullah Zadr": "Wahidullah Zadran",
    "Wanindu Hasara": "Wanindu Hasaranga",
    "Waqar Salamkhe": "Waqar Salamkheil",
    "Washington Sun": "Washington Sundar",
    "Yashasvi Jaiswa": "Yashasvi Jaiswal",
    "Yuzvendra Chah": "Yuzvendra Chahal"
}

def generate_player_id(name):
    clean_name = re.sub(r'[^a-zA-Z\s]', '', str(name)).strip().lower()
    parts = clean_name.split()
    random_num = random.randint(10, 99)
    if len(parts) >= 2:
        return f"{parts[0][0]}_{parts[1]}_{random_num}"
    return f"{parts[0]}_{random_num}"

print(f"Reading directly from {file_path}...")

try:
    # Read the PDF directly page by page!
    reader = PdfReader(file_path)
    content = ""
    for page in reader.pages:
        content += page.extract_text() + "\n"
        
    # 🎯 THE HEAT-SEEKING MISSILE
    pattern = re.compile(
        r'([A-Za-z\s\-\']+?)\s+'
        r'(RHP|LHP|Off Spin|Leg Spin|SLA Spin|Leg/Off Spin|Ambidextrous|Leg/Mystery|LWS)\s+'
        r'([A-Z\s\(\)]+?)\s+'
        r'(\d{2})\s+'
        r'(\d)\s+'
        r'([\d\.]+)\s+'
        r'([\d\.]+)\s+'
        r'([\d\.]+)\s+'
        r'([\d\.]+)', 
        re.IGNORECASE
    )
    
    matches = pattern.finditer(content)
    
    for match in matches:
        raw_name = match.group(1).strip().replace('\n', ' ')
        name = AI_NAME_FIXER.get(raw_name, raw_name)
        
        dna = match.group(3).strip().replace('\n', '')
        if "DEATH SPECIA" in dna: dna = "DEATH SPECIALIST"
        if "NEW BALL SWI" in dna: dna = "NEW BALL SWING"
        if "STRIKE SPINNE" in dna: dna = "STRIKE SPINNER"
        if "ENFORCER" in dna: dna = "ENFORCER (PACE)"
        
        player_id = generate_player_id(name)
        
        player_data = {
            "player_id": player_id,
            "team_id": "tbd",
            "name": name,
            "role": "BOWL",
            "type": match.group(2).strip(),
            "dna_category": dna,
            "internal_score": match.group(4).strip(),
            "EXP_TIER": match.group(5).strip(),
            "NEUTRAL UNIT": match.group(6).strip(),
            "FLAT PITCH UN": match.group(7).strip(),
            "SPIN PITCH UN": match.group(8).strip(),
            "PACE PITCH UNIT PER OVER": match.group(9).strip()
        }
        
        db.collection("players").document(player_id).set(player_data)
        print(f"✅ Uploaded: {name} | Type: {player_data['type']} | Score: {player_data['internal_score']}")
        success_count += 1
        
    print(f"\n🚀 BOOM! {success_count} Bowlers successfully extracted straight from the PDF!")

except FileNotFoundError:
    print(f"\n❌ Error: Could not find '{file_path}'. Make sure your PDF is inside the backend folder!")
except Exception as e:
    print(f"\n❌ An error occurred: {e}")