import firebase_admin
from firebase_admin import credentials, firestore
import csv
import random
import re

# 1. Connect to Firebase
print("Connecting to Firebase...")
cred = credentials.Certificate("serviceAccountKey.json")
if not firebase_admin._apps:
    firebase_admin.initialize_app(cred)
db = firestore.client()

csv_file_path = "clean_batters.csv" 
success_count = 0
error_count = 0

def generate_player_id(name):
    clean_name = re.sub(r'[^a-zA-Z\s]', '', str(name)).strip().lower()
    if not clean_name:
        return f"unknown_{random.randint(1000, 9999)}"
        
    parts = clean_name.split()
    random_num = random.randint(10, 99)
    if len(parts) >= 2:
        return f"{parts[0][0]}_{parts[1]}_{random_num}"
    return f"{parts[0]}_{random_num}"

print(f"Reading clean data from {csv_file_path}...")

try:
    with open(csv_file_path, mode='r', encoding='utf-8-sig') as file:
        csv_reader = csv.DictReader(file)
        
        for row in csv_reader:
            keys = list(row.keys())
            if not keys: continue
            
            first_column_key = keys[0] 
            raw_name = str(row.get(first_column_key, '')).strip()
            
            if not raw_name:
                continue 
            
            try:
                player_id = generate_player_id(raw_name)
                
                # 🚨 THE VACUUM: Clean the data dictionary before sending to Firebase
                clean_player_data = {}
                for key, value in row.items():
                    # Only keep columns that actually have a valid text name
                    if key is not None and str(key).strip() != "":
                        safe_key = str(key).strip().replace('/', '_') # Firebase hates slashes in column names
                        clean_player_data[safe_key] = str(value).strip() if value is not None else ""
                
                # Set up the core database fields
                clean_player_data["name"] = raw_name
                if first_column_key != "name" and first_column_key in clean_player_data:
                    del clean_player_data[first_column_key]
                    
                clean_player_data["player_id"] = player_id
                clean_player_data["team_id"] = "tbd"
                
                # Upload the vacuumed data to Firestore
                db.collection("players").document(player_id).set(clean_player_data)
                print(f"✅ Uploaded: {raw_name}")
                success_count += 1
                
            except Exception as inner_e:
                print(f"⚠️ Skipped '{raw_name}' due to error: {inner_e}")
                error_count += 1

    print(f"\n🚀 BOOM! {success_count} players successfully uploaded with ALL their original stats!")
    if error_count > 0:
        print(f"⚠️ Note: {error_count} messy rows were skipped.")

except FileNotFoundError:
    print(f"\n❌ Error: Could not find '{csv_file_path}'. Make sure it's saved in the backend folder!")
except Exception as e:
    print(f"\n❌ A critical error occurred: {e}")