# Multiplayer

Drive with 2 to 16 players on a local network or over a direct connection. There are no accounts and no central service. The game opens no network connection until you search, join or host, and offline play never needs one.

## Host a game

1. Select **Online** in the main menu and set your driver name.
2. Select **Host a game**, choose a name, an optional password, the number of players and who can join:
   - **Local network**: other computers with a private address (192.168.x.x, 10.x.x.x and so on).
   - **This computer**: only programs on the same machine.
3. Select **Open the lobby**. Free roam starts at once; every other mode waits in the lobby.

Others need UDP port 27460 on your computer. On Fedora:

```bash
sudo firewall-cmd --add-port=27460/udp          # the game
sudo firewall-cmd --add-port=27461-27463/udp    # so that others can find it by searching
```

These rules last until the next restart; add `--permanent` to a second run to keep them.

The host's computer runs the game for everyone. When the host leaves, the session ends; it does not move to another player. Use a [dedicated server](SERVER.md) for games that should stay open or accept players over the internet.

## Join a game

- **Search the local network** lists the games that answer, with their mode and number of players.
- **Server address** accepts `192.168.1.20`, `192.168.1.20:27460`, `name.lan` or `[fd12::5]:27460`. Enter the password first if there is one, then select **Join this address**.

If your connection drops, the game tries to return for up to 50 seconds and gives you back your place, car and points. While that lasts, others see you as LOST.

## In the lobby

| Row | What it does |
|---|---|
| Mode, Course, Laps, Minutes, Weather, Time of day | Rules, chosen by the host |
| Contact | Off lets cars pass through each other |
| Upgrades | "Stock cars" gives every car of one type the same performance. "Allowed" uses your garage upgrades, which the server cannot verify |
| Ready | Tell the others you are ready. A dedicated server starts when everyone is |
| Start now | The host starts the race |
| Just watch | Follow the other cars; steer left or right to change the car |
| Chat | Type and press Enter |
| Remove, Ban | For the host. Press twice |

Press **Enter** while driving to open the lobby and chat; **Back to the road** returns. Pausing does not stop the others. **R** puts you back on the road. **Save and exit to menu** leaves the game.

Others see your car as you built it: paint, vinyls, wheels, body parts, underglow, race number and plate.

## Modes

| Mode | Rules |
|---|---|
| Free roam | Everyone drives where they like. Join and leave at any time |
| Street race | Gates in order, one to nine laps on circuits. First across the line wins |
| Time trial | Everyone at once, without contact, against the clock |
| Drag race | A straight sprint |
| Drift battle | Most drift points when the time is up |

Points add up over a session: 10, 8, 6, 5, 4, 3, 2, 1. Someone who joins during a race watches until the next one. Online results leave your career unchanged. Online play uses arcade damage and omits traffic, police and pit stops.

On the current source build, hold nitro while accelerating for unlimited boost. Press **G** or tap the wrench to repair the car in place. Use a matching game and server build so both run the same physics.

## How it feels at higher ping

The server decides everything. Your own car responds at once because your game predicts it with the same simulation, and small corrections are blended in. Other cars are shown a moment late, except close to you, where they are predicted forward so that contact happens where you see it. All cars are released at the same instant whatever their ping.

Automated tests cover 0 to 200 ms of latency, jitter, up to 10 % packet loss, duplicated and reordered packets, and sixteen simulated drivers. It has not yet been tried between real computers over the internet.

## Problems

| Message or symptom | What to check |
|---|---|
| No answer from ... | Address, port, and the host's firewall. Networks for guests often block traffic between devices |
| Search finds nothing | UDP 27461 to 27463 on the host. Join by address instead |
| The server runs another version | Everyone needs the same release |
| This server only accepts players from its own network | A game hosted from the menu accepts private addresses only. Use a VPN, or a dedicated server with `public = yes` |
| Port is in use | Another game or server runs on this computer. Choose another port |
