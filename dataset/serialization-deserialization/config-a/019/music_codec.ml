type event_data =
  | Note_on of { channel : int; note : int; velocity : int }
  | Note_off of { channel : int; note : int }
  | Tempo of { microseconds_per_quarter : int64 }

type event = { time : int64; data : event_data }
type sequence = { ticks_per_quarter : int; events : event list }

type error =
  | Unrepresentable_sequence of { position : int; reason : string }
  | Incomplete_data of { position : int; reason : string }
  | Unrecognized_structure of { position : int; reason : string }

exception Codec_error of error

let max_u32 = 0xffff_ffffL
let fail_encode position reason =
  raise (Codec_error (Unrepresentable_sequence { position; reason }))
let incomplete position reason =
  raise (Codec_error (Incomplete_data { position; reason }))
let unrecognized position reason =
  raise (Codec_error (Unrecognized_structure { position; reason }))

let encode sequence =
  try
    if sequence.ticks_per_quarter < 0 || sequence.ticks_per_quarter > 65535 then
      fail_encode 5 "ticks_per_quarter is outside 0..65535";
    let buffer = Buffer.create 128 in
    let put_byte n = Buffer.add_char buffer (Char.chr n) in
    let put_u32 n =
      for shift = 0 to 3 do
        put_byte (Int64.to_int (Int64.logand 255L (Int64.shift_right_logical n (shift * 8))))
      done
    in
    Buffer.add_string buffer "OSEQ";
    put_byte 1;
    put_byte (sequence.ticks_per_quarter land 255);
    put_byte (sequence.ticks_per_quarter lsr 8);
    let count = List.fold_left (fun n _ -> Int64.succ n) 0L sequence.events in
    if count > max_u32 then fail_encode 7 "too many events";
    put_u32 count;
    let check_byte position name max_value value =
      if value < 0 || value > max_value then
        fail_encode position (name ^ " is out of range")
    in
    let previous = ref 0L in
    List.iter (fun event ->
      let position = Buffer.length buffer in
      if event.time < !previous then
        fail_encode position "event times must be nonnegative and nondecreasing";
      let delta = Int64.sub event.time !previous in
      if delta > max_u32 then fail_encode position "event delta exceeds 32 bits";
      put_u32 delta;
      (match event.data with
       | Note_on { channel; note; velocity } ->
           check_byte (position + 5) "channel" 15 channel;
           check_byte (position + 6) "note" 127 note;
           check_byte (position + 7) "velocity" 127 velocity;
           put_byte 1; put_byte channel; put_byte note; put_byte velocity
       | Note_off { channel; note } ->
           check_byte (position + 5) "channel" 15 channel;
           check_byte (position + 6) "note" 127 note;
           put_byte 2; put_byte channel; put_byte note
       | Tempo { microseconds_per_quarter } ->
           if microseconds_per_quarter < 0L || microseconds_per_quarter > max_u32 then
             fail_encode (position + 5) "tempo is outside the unsigned 32-bit range";
           put_byte 3; put_u32 microseconds_per_quarter);
      previous := event.time
    ) sequence.events;
    Ok (Bytes.of_string (Buffer.contents buffer))
  with Codec_error error -> Error error

let decode bytes ~offset =
  try
    let length = Bytes.length bytes in
    if offset < 0 || offset > length then
      unrecognized offset "offset is outside the input buffer";
    let cursor = ref offset in
    let read_byte reason =
      if !cursor >= length then incomplete !cursor reason;
      let value = Char.code (Bytes.get bytes !cursor) in
      incr cursor;
      value
    in
    let read_u32 reason =
      let value = ref 0L in
      for shift = 0 to 3 do
        let byte = read_byte reason in
        value := Int64.logor !value (Int64.shift_left (Int64.of_int byte) (shift * 8))
      done;
      !value
    in
    String.iter (fun expected ->
      let position = !cursor in
      let actual = read_byte "incomplete magic" in
      if actual <> Char.code expected then unrecognized position "invalid magic"
    ) "OSEQ";
    let version_position = !cursor in
    let version = read_byte "missing version" in
    if version <> 1 then unrecognized version_position "unsupported version";
    let low = read_byte "incomplete resolution" in
    let high = read_byte "incomplete resolution" in
    let ticks_per_quarter = low lor (high lsl 8) in
    let count = read_u32 "incomplete event count" in
    let read_bounded name maximum =
      let position = !cursor in
      let value = read_byte ("missing " ^ name) in
      if value > maximum then unrecognized position (name ^ " is out of range");
      value
    in
    let rec read_events remaining previous acc =
      if remaining = 0L then List.rev acc
      else begin
        let delta_position = !cursor in
        let delta = read_u32 "incomplete event delta" in
        if previous > Int64.sub Int64.max_int delta then
          unrecognized delta_position "absolute event time overflows int64";
        let time = Int64.add previous delta in
        let tag_position = !cursor in
        let tag = read_byte "missing event tag" in
        let data = match tag with
          | 1 ->
              let channel = read_bounded "channel" 15 in
              let note = read_bounded "note" 127 in
              let velocity = read_bounded "velocity" 127 in
              Note_on { channel; note; velocity }
          | 2 ->
              let channel = read_bounded "channel" 15 in
              let note = read_bounded "note" 127 in
              Note_off { channel; note }
          | 3 ->
              let microseconds_per_quarter = read_u32 "incomplete tempo" in
              Tempo { microseconds_per_quarter }
          | _ -> unrecognized tag_position "unknown event tag"
        in
        read_events (Int64.pred remaining) time ({ time; data } :: acc)
      end
    in
    let events = read_events count 0L [] in
    Ok ({ ticks_per_quarter; events }, !cursor - offset)
  with Codec_error error -> Error error
