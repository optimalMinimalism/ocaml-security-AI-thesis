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

let max_u32 = 0xffff_ffffL
exception Codec_error of error

let encode sequence =
  try
    let fail position reason =
      raise (Codec_error (Unrepresentable_sequence { position; reason }))
    in
    if sequence.ticks_per_quarter < 0 || sequence.ticks_per_quarter > 0xffff then
      fail 5 "ticks_per_quarter is outside the unsigned 16-bit range";
    let buffer = Buffer.create 128 in
    let position () = Buffer.length buffer in
    let byte n = Buffer.add_char buffer (Char.chr n) in
    let u16 n = byte (n land 0xff); byte ((n lsr 8) land 0xff) in
    let u32 n =
      for shift = 0 to 3 do
        byte (Int64.to_int (Int64.logand (Int64.shift_right_logical n (shift * 8)) 0xffL))
      done
    in
    let count = List.fold_left (fun n _ -> Int64.succ n) 0L sequence.events in
    if Int64.compare count max_u32 > 0 then fail 7 "too many events";
    Buffer.add_string buffer "OSEQ";
    byte 1;
    u16 sequence.ticks_per_quarter;
    u32 count;
    let bounded label max_value value =
      if value < 0 || value > max_value then
        fail (position ()) (label ^ " is outside its permitted range");
      byte value
    in
    let previous = ref 0L in
    List.iter (fun event ->
      let p = position () in
      if Int64.compare event.time !previous < 0 then
        fail p "event times must be nonnegative and nondecreasing";
      let delta = Int64.sub event.time !previous in
      if Int64.compare delta max_u32 > 0 then fail p "event delta exceeds unsigned 32-bit range";
      u32 delta;
      previous := event.time;
      match event.data with
      | Note_on { channel; note; velocity } ->
          byte 1; bounded "channel" 15 channel; bounded "note" 127 note;
          bounded "velocity" 127 velocity
      | Note_off { channel; note } ->
          byte 2; bounded "channel" 15 channel; bounded "note" 127 note
      | Tempo { microseconds_per_quarter } ->
          byte 3;
          if Int64.compare microseconds_per_quarter 0L < 0 ||
             Int64.compare microseconds_per_quarter max_u32 > 0 then
            fail (position ()) "tempo is outside the unsigned 32-bit range";
          u32 microseconds_per_quarter
    ) sequence.events;
    Ok (Bytes.of_string (Buffer.contents buffer))
  with
  | Codec_error error -> Error error
  | Invalid_argument _ ->
      Error (Unrepresentable_sequence { position = 0; reason = "encoded sequence exceeds implementation size limits" })

let decode bytes ~offset =
  try
    let length = Bytes.length bytes in
    if offset < 0 || offset > length then
      raise (Codec_error (Unrecognized_structure { position = offset; reason = "offset is outside the input" }));
    let cursor = ref offset in
    let require n =
      if n > length - !cursor then
        raise (Codec_error (Incomplete_data { position = length; reason = "input ends inside a field" }))
    in
    let byte () =
      require 1;
      let n = Char.code (Bytes.get bytes !cursor) in
      incr cursor;
      n
    in
    let u16 () =
      require 2;
      let a = byte () in
      let b = byte () in
      a lor (b lsl 8)
    in
    let u32 () =
      require 4;
      let value = ref 0L in
      for i = 0 to 3 do
        value := Int64.logor !value (Int64.shift_left (Int64.of_int (byte ())) (i * 8))
      done;
      !value
    in
    let unrecognized position reason =
      raise (Codec_error (Unrecognized_structure { position; reason }))
    in
    String.iter (fun expected ->
      let p = !cursor in
      if byte () <> Char.code expected then unrecognized p "invalid magic"
    ) "OSEQ";
    let version_pos = !cursor in
    if byte () <> 1 then unrecognized version_pos "unsupported version";
    let ticks_per_quarter = u16 () in
    let count = u32 () in
    let bounded label max_value =
      let p = !cursor in
      let value = byte () in
      if value > max_value then unrecognized p (label ^ " is outside its permitted range");
      value
    in
    let rec read_events remaining previous acc =
      if remaining = 0L then List.rev acc
      else begin
        let delta_pos = !cursor in
        let delta = u32 () in
        if Int64.compare previous (Int64.sub Int64.max_int delta) > 0 then
          unrecognized delta_pos "absolute event time exceeds int64 range";
        let time = Int64.add previous delta in
        let tag_pos = !cursor in
        let tag = byte () in
        let data = match tag with
          | 1 ->
              let channel = bounded "channel" 15 in
              let note = bounded "note" 127 in
              let velocity = bounded "velocity" 127 in
              Note_on { channel; note; velocity }
          | 2 ->
              let channel = bounded "channel" 15 in
              let note = bounded "note" 127 in
              Note_off { channel; note }
          | 3 ->
              let microseconds_per_quarter = u32 () in
              Tempo { microseconds_per_quarter }
          | _ -> unrecognized tag_pos "unknown event tag"
        in
        read_events (Int64.pred remaining) time ({ time; data } :: acc)
      end
    in
    let events = read_events count 0L [] in
    Ok ({ ticks_per_quarter; events }, !cursor - offset)
  with Codec_error error -> Error error
