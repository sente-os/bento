module Message = Guitype_haiku.Message

type error = Guitype_haiku.error

let name = "repo_name"
let url = "repo_url"
let fields path = if Sys.file_exists path then Message.read path else Ok []

let read path =
  Result.map
    (fun fields ->
      let strings field =
        List.filter_map
          (function
            | Message.String s -> Some s
            | Int32 _ | Int64 _ | Bool _ | Float _ | Rect _ | Message _ -> None)
          (Message.find field fields)
      in
      List.of_seq
        (Seq.zip (List.to_seq (strings name)) (List.to_seq (strings url))))
    (fields path)

let write path repositories =
  Result.bind (fields path) (fun fields ->
      let others =
        List.filter
          (fun (field, _) ->
            not (String.equal field name || String.equal field url))
          fields
      in
      let strings field pick =
        List.map
          (fun repository -> (field, Message.String (pick repository)))
          repositories
      in
      Message.write path (others @ strings name fst @ strings url snd))
