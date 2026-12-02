# Bluetooth protocol v1

The camera advertises as `WearableCam` with service UUID `35045262-27AE-4696-8847-FD5988704DDE`.

| Full characteristic UUID | GATT property |
| --- | --- |
| `35045262-27AE-4696-8847-FD5988704DE5` | Command, write with response |
| `35045262-27AE-4696-8847-FD5988704DE6` | Reply, notify |
| `35045262-27AE-4696-8847-FD5988704DE7` | Payload, read |

Subscribe to **Reply** before sending a command. The request layout is `token:u16, opcode:u8, arguments`. The GATT write acknowledgment confirms receipt at the transport layer. The command result arrives as a five-byte notification with `token:u16, result:u8, payloadLength:u16`. Match the token. If `payloadLength` is nonzero, read **Payload** and verify its length. Complete that read before issuing another command. The payload characteristic holds at most 512 bytes and may require a GATT long read at the negotiated MTU. All multi-byte fields are little-endian.

| Opcode | Command | Arguments | Successful payload |
| --- | --- | --- | --- |
| 1 | Status | Empty | `version:u8, flags:u8, recordingMode:u8, lastCaptureError:u8, frames:u32` |
| 2 | Set flash | `enabled:u8` (0 or 1) | Empty |
| 3 | Take photo | Empty | `assetID:u32` |
| 4 | Start recording | `mode:u8, intervalMs:u32` | `assetID:u32` |
| 5 | Stop recording | Empty | `assetID:u32` |
| 6 | List files | `beforeID:u32` (0 for newest) | Up to 12 entries of `assetID:u32, mode:u8, sizeBytes:u32`, in descending ID order |
| 7 | Read file | `assetID:u32, mode:u8, offset:u32` | Up to 512 raw bytes from the offset |

Status flags are camera ready (bit 0), SD ready (bit 1), and flash enabled (bit 2). Modes are idle (0), photo (1), stop motion (2), and video (3). Only modes 2 and 3 can be started as recordings. Stop motion accepts 1,000–3,600,000 ms and video expects zero. Stop motion captures its first frame immediately. List and read are available while idle. An empty list means no further files. Page by using the last returned ID as the next exclusive `beforeID`.

Result codes are success (0), invalid command (1), busy recording (2), camera error (3), SD error (4), and file unavailable (5). Error replies have no payload. If a capture command times out, reconnect and check status and the catalog before submitting it again.

## Camera file format

Photos contain JPEG bytes. A clip is a stream of records with `elapsedMs:u32, jpegLength:u32, jpegBytes[jpegLength]`. The first timestamp is zero, later timestamps increase, and EOF ends the stream. The catalog identifies whether a clip is stop motion or video. Use the timestamps for video playback and a separate playback rate for stop motion. The iPhone exporter uses 12 fps for stop motion.
