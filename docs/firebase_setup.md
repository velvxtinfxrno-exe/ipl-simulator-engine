# Firebase setup for online auctions

Project: `ipl-simulator-2026` (https://console.firebase.google.com/project/ipl-simulator-2026)

## 1. Turn on anonymous sign-in (once)

Authentication → **Get started** → Sign-in method → **Anonymous** → Enable → Save.
Players never see a login; each device just gets an id so the rules below can protect rooms.

## 2. Add the rooms rules (once)

Firestore Database → **Rules**. Keep your existing rules and add this block inside
`match /databases/{database}/documents { ... }`, then **Publish**:

```
    // Online auction rooms (rooms/{CODE}).
    match /rooms/{code} {
      // Anyone signed in (anonymously) can see a room they have the code for.
      allow read: if request.auth != null;
      // Only the person creating the room can be its host, and it starts in the lobby.
      allow create: if request.auth != null
        && request.resource.data.host == request.auth.uid
        && request.resource.data.status == 'lobby'
        && request.resource.data.code == code;
      // Players and the host update the room (bids, seats, results), but nobody can
      // change who the host is, the room code or the player order.
      allow update: if request.auth != null
        && request.resource.data.host == resource.data.host
        && request.resource.data.code == resource.data.code
        && request.resource.data.order == resource.data.order;
      allow delete: if request.auth != null && resource.data.host == request.auth.uid;
    }
```

**What these rules do not stop:** a player who edits the app could still write an
illegal bid into a room. That is fine for playing with friends; checking every bid on a
server (Cloud Functions) can come later if strangers play together.
