# ApolloCX16 BBS Runtime Specification

Status: initial specification, version 0.1

This document records the BBS layout and account model agreed for the native Commander X16 implementation. It is deliberately small so new commands and MCI codes can be added without changing the file naming scheme.

## 1. Display assets

Display assets are plain text files stored in the repository's `assets/` directory and copied to the BBS disk by the disk-image/build process. The three-character extension selects the terminal character set. Initial editable ASCII templates have been created for every menu and screen in both extensions; `.ANS` and `.PET` currently contain identical plain ASCII so they work on either terminal while artwork and native control codes are deferred:

- `.ANS` — ANSI output.
- `.PET` — PETSCII output.

Menu files:

| File stem | Purpose |
|---|---|
| `+MMENU` | Main menu |
| `+MSGMENU` | Message menu |
| `+SYSOP` | SysOp menu |
| `+FMENU` | File menu |
| `+NEWS` | News and bulletins menu |

The runtime selects the matching extension for the caller's terminal mode, for example `assets/+MMENU.ANS` or `assets/+MMENU.PET`. Menu command labels in these starter files are provisional until the command set is finalized.

Screen files:

| File stem | When displayed |
|---|---|
| `-START` | Immediately after connection, before logon |
| `-WELCOME` | After successful logon |
| `-GOODBYE` | During logoff |

The same `.ANS` / `.PET` selection applies to screens. Missing optional display files must not crash or strand a caller; the runtime should continue with the next BBS state and report missing assets to the SysOp/log.

## 2. MCI

The initial MCI introducer is the literal opening brace: `{`.

Initial tokens:

| Token | Behavior |
|---|---|
| `{CLEAR}` | Clear the caller's screen using the active terminal mode. |
| `{MORE}` | Pause at the current page boundary and ask `More? (Y/N)`. Y continues; N stops the current display. |

MCI matching is case-insensitive. Unknown tokens are emitted literally rather than silently discarded. The parser must be length-bounded and must not read past the end of a display file. Additional tokens can be registered later without changing the introducer.

Pagination counts displayed rows, not raw source bytes. ANSI escape sequences and MCI tokens do not consume screen columns or rows. PETSCII control sequences likewise do not count as printable columns. The initial default page height should be configurable rather than embedded in every menu or screen.

## 3. User record

A user record contains only the fields needed by the BBS:

1. Handle
2. First name
3. Last name
4. Email address (used for validation)
5. City
6. State / region
7. Country
8. Access level
9. Access flags

The first implementation should keep the registration prompts short and store the record in a compact, versioned format suitable for an 8-bit machine. Password handling and email validation workflow will be specified separately before they are implemented; email is not itself an authentication secret.

## 4. Access model

Every account has one numeric level and a set of zero or more letter flags.

Built-in levels:

| Level | Name | Meaning |
|---:|---|---|
| 0 | New User | Newly registered, not yet validated |
| 1 | Validated | Validated general member |
| 99 | SysOp | Full system operator access |

Levels between these values are available for custom definitions. The SysOp menu will eventually manage custom levels and their descriptions.

Flags are the letters A through Z. A menu command, section, or operation may require a minimum level, one or more flags, or both. The access check must support an explicit policy for whether multiple required flags mean ALL or ANY; this must be stated by each protected item rather than assumed globally. A user's level and flags are independent: a high level does not implicitly grant every letter flag unless the policy explicitly says so.

## 5. Runtime architecture

The intended split is:

- **BASIC command interpreter:** loads menus/screens, interprets menu selections and command definitions, handles high-level BBS flow, and calls machine-language services with `SYS`.
- **65C02 assembly services:** terminal input/output, cursor and line editing, ANSI/PETSCII control, bounded file I/O, MCI expansion, pagination, account lookup, and access checks.
- **Data/display files:** menus, screens, user records, level definitions, message-base indexes, and message files remain on disk rather than being compiled into the program.

Assembly entry points must have a documented calling convention: input registers/memory, return values, error codes, and preserved registers. The BASIC interpreter must not duplicate low-level terminal or file logic.

## Native X16 implementation status

The initial SD-card display loader is implemented. It reads the following files from the card root through a bounded sequential KERNAL file channel:

- `-START.PET`, `-WELCOME.PET`, and `-GOODBYE.PET`
- `+MMENU.PET`, `+MSGMENU.PET`, `+FMENU.PET`, `+NEWS.PET`, and `+SYSOP.PET`

The message menu is connected to the current message read/list/post routines. The file, news, and SysOp menus display and return on Q, but their commands are not implemented yet. The current loader uses PET variants only. ANSI/PET mode negotiation, MCI token expansion (including `{CLEAR}` and `{MORE}`), and pagination remain outstanding.

Run `make sdcard` and copy the contents of `build/sdcard/` into the SD-card root. The packaging step includes the PRG and all 16 editable display files.

## 6. Implementation order

1. Make current message deletion report and handle the actual DOS result; restore reliable editing, including visible cursor and delete/backspace.
2. Separate terminal mode and display output from menu logic.
3. Add the bounded display-file reader, MCI parser, and pagination.
4. Load the six menu/screen stems using the caller's `.ANS` or `.PET` mode.
5. Add user records, registration, validation state, levels, and flags.
6. Add the command interpreter and SysOp management of custom levels.
7. Add commands and additional MCI tokens incrementally as they are specified.

The existing prototype's fixed 255-message-file scan is not the target message architecture. Message storage must be brought back into line with Apollo's indexed message-base model before it is treated as complete.
