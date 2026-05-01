import firebase_admin
from firebase_admin import credentials, firestore

# 1. Connect to Firebase
print("Connecting to Firebase...")
cred = credentials.Certificate("serviceAccountKey.json")
if not firebase_admin._apps:
    firebase_admin.initialize_app(cred)
db = firestore.client()

print("Scanning database for clones...")

def run_merger():
    players_ref = db.collection("players")
    docs = players_ref.stream()

    players_by_name = {}
    for doc in docs:
        data = doc.to_dict()
        name = data.get("name", "Unknown")
        if name not in players_by_name:
            players_by_name[name] = []
        players_by_name[name].append({"id": doc.id, "data": data})

    merged_count = 0

    for name, profiles in players_by_name.items():
        if len(profiles) > 1:
            bat_profile = None
            bowl_profile = None
            
            # 🚨 THE FIX: Identify profiles based on their unique STATS, not their role!
            for p in profiles:
                keys = p["data"].keys()
                # Batting profiles have "OPTIMAL POSITIONS" or a capital "DNA Category"
                if "OPTIMAL POSITIONS" in keys or "DNA Category" in keys:
                    bat_profile = p
                # Bowling profiles have "PACE PITCH UNIT PER OVER" or a lowercase "dna_category"
                if "PACE PITCH UNIT PER OVER" in keys or "dna_category" in keys:
                    bowl_profile = p
            
            # If we successfully found both sides of the coin, merge them!
            if bat_profile and bowl_profile:
                bat_data = bat_profile["data"]
                bowl_data = bowl_profile["data"]
                
                # Determine the highest score to display on the main UI card
                bat_score = int(bat_data.get("Internal Score", bat_data.get("internal_score", 0)))
                bowl_score = int(bowl_data.get("Internal Score", bowl_data.get("internal_score", 0)))
                max_score = max(bat_score, bowl_score)

                # Create the ultimate All-Rounder profile
                merged_data = {
                    "player_id": bat_profile["id"], 
                    "name": name,
                    "team_id": bat_data.get("team_id", "tbd"), 
                    "role": "AR", # Upgraded to All-Rounder!
                    "Internal Score": str(max_score),
                    
                    # Store Batting DNA safely
                    "bat_dna": bat_data.get("DNA Category", ""),
                    "bat_type": bat_data.get("Type", ""),
                    "bat_score": str(bat_score),
                    "bat_flat": bat_data.get("FLAT PITCH UN", "0"),
                    "bat_spin": bat_data.get("SPIN PITCH UN", "0"),
                    "bat_pace": bat_data.get("PACE PITCH U", "0"),
                    
                    # Store Bowling DNA safely
                    "bowl_dna": bowl_data.get("dna_category", ""),
                    "bowl_type": bowl_data.get("type", ""),
                    "bowl_score": str(bowl_score),
                    "bowl_flat": bowl_data.get("FLAT PITCH UN", "0"),
                    "bowl_spin": bowl_data.get("SPIN PITCH UN", "0"),
                    "bowl_pace": bowl_data.get("PACE PITCH UNIT PER OVER", "0"),
                }

                # 1. Update the Main Profile
                players_ref.document(bat_profile["id"]).set(merged_data)
                
                # 2. Delete the redundant Clone
                players_ref.document(bowl_profile["id"]).delete()
                
                print(f"✅ Successfully fused {name} into an All-Rounder!")
                merged_count += 1

    print(f"\n🚀 BOOM! Database Cleaned. {merged_count} duplicate players were successfully fused together.")

# Run it!
try:
    run_merger()
except Exception as e:
    print(f"❌ An error occurred: {e}")