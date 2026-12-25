// DO NOT EDIT. This is code generated via package:intl/generate_localized.dart
// This is a library that provides messages for a zh_HK locale. All the
// messages from the main program should be duplicated here with the same
// function name.

// Ignore issues from commonly used lints in this file.
// ignore_for_file:unnecessary_brace_in_string_interps, unnecessary_new
// ignore_for_file:prefer_single_quotes,comment_references, directives_ordering
// ignore_for_file:annotate_overrides,prefer_generic_function_type_aliases
// ignore_for_file:unused_import, file_names, avoid_escaping_inner_quotes
// ignore_for_file:unnecessary_string_interpolations, unnecessary_string_escapes

import 'package:intl/intl.dart';
import 'package:intl/message_lookup_by_library.dart';

final messages = new MessageLookup();

typedef String MessageIfAbsent(String messageStr, List<dynamic> args);

class MessageLookup extends MessageLookupByLibrary {
  String get localeName => 'zh_HK';

  static String m0(percent) => "${percent}%";

  static String m1(player) => "${player}吃掉的棋子";

  static String m2(square) => "空格 ${square}";

  static String m3(seconds) => "+${seconds}秒";

  static String m4(points) => "子力領先 ${points} 分";

  static String m5(count) => "${count} 分鐘";

  static String m6(count) => "${count} 回合";

  static String m7(current, total) => "第 ${current} 步，共 ${total} 步";

  static String m8(current, total, side) =>
      "第 ${current}/${total} 步：為${side}走棋";

  static String m9(completed, total) => "已完成 ${completed}/${total} 個開局";

  static String m10(value) => "損失 ${value} 個兵的局面分";

  static String m11(piece, square) => "${square} 上的${piece}";

  static String m12(count) => "另有 ${count} 局舊對局需進階版查看。";

  static String m13(count) => "今日還剩 ${count} 道免費習題";

  static String m14(count) => "今日還剩 ${count} 次免費覆盤";

  static String m15(price) => "解鎖進階版 ${price}";

  static String m16(current, total) => "第 ${current}/${total} 題";

  static String m17(piece, support, square) =>
      "封鎖逃路：${support} 上的${piece}控制 ${square}。";

  static String m18(from, king, target) =>
      "馬在 ${from} 將軍攻擊 ${king} 上的王，同時攻擊 ${target}。";

  static String m19(line) => "一種解法：${line}。";

  static String m20(square) => "位於 ${square} 的王已被將死：無法逃離、吃掉將軍棋子或墊子解將。";

  static String m21(piece, from, to) => "${piece}：${from} → ${to}。";

  static String m22(squares) => "防守方在 ${squares} 的兵擋住了己方王的逃路。";

  static String m23(square, piece) => "兵到達 ${square}，升變為${piece}。";

  static String m24(reply, finish) => "對方走 ${reply} 後，${finish} 將死。";

  static String m25(piece, support, square) =>
      "支援：${support} 上的${piece}保護 ${square}。";

  static String m26(count) => "連續：${count} 天";

  static String m27(completed, total) => "已完成 ${completed}/${total} 道題";

  static String m28(solved, total) => "已完成 ${solved}/${total}";

  static String m29(current, total, classification) =>
      "第 ${current}/${total} 步：${classification}";

  final messages = _notInlinedMessages(_notInlinedMessages);
  static Map<String, Function> _notInlinedMessages(_) => <String, Function>{
    "AI_Difficulty": MessageLookupByLibrary.simpleMessage("AI難度"),
    "AI_is_thinking": MessageLookupByLibrary.simpleMessage("AI正在思考"),
    "Accuracy": MessageLookupByLibrary.simpleMessage("精準度"),
    "Accuracy_Percent": m0,
    "Agree_Draw": MessageLookupByLibrary.simpleMessage("同意"),
    "Analyzing_Game": MessageLookupByLibrary.simpleMessage("正在深度分析..."),
    "Appearance": MessageLookupByLibrary.simpleMessage("外觀"),
    "Assists_And_Feedback": MessageLookupByLibrary.simpleMessage("輔助與回饋"),
    "Auto_Play": MessageLookupByLibrary.simpleMessage("自動播放"),
    "Back": MessageLookupByLibrary.simpleMessage("返回"),
    "Best_Move": MessageLookupByLibrary.simpleMessage("最佳走法"),
    "Biggest_Mistake": MessageLookupByLibrary.simpleMessage("最大失誤"),
    "Black": MessageLookupByLibrary.simpleMessage("黑棋"),
    "Black_In_Check": MessageLookupByLibrary.simpleMessage("黑方被將軍"),
    "Black_Resigned": MessageLookupByLibrary.simpleMessage("白方勝 · 黑方認輸"),
    "Black_Wins": MessageLookupByLibrary.simpleMessage("黑棋獲勝！"),
    "Blacks_Turn": MessageLookupByLibrary.simpleMessage("輪到黑棋"),
    "Blunder": MessageLookupByLibrary.simpleMessage("嚴重失誤"),
    "Blunder_Explanation": MessageLookupByLibrary.simpleMessage(
      "這步棋會損失大量子力，或讓對手發動決定性進攻。",
    ),
    "Board_Coordinates": MessageLookupByLibrary.simpleMessage("棋盤座標"),
    "Board_Coordinates_Description": MessageLookupByLibrary.simpleMessage(
      "在棋盤邊緣顯示橫縱座標。",
    ),
    "Board_Cue_Capture": MessageLookupByLibrary.simpleMessage("吃子"),
    "Board_Cue_Check": MessageLookupByLibrary.simpleMessage("被將軍"),
    "Board_Cue_Legal_Move": MessageLookupByLibrary.simpleMessage("合法走法"),
    "Board_Display": MessageLookupByLibrary.simpleMessage("棋盤顯示"),
    "Board_Theme": MessageLookupByLibrary.simpleMessage("棋盤主題"),
    "Cancel": MessageLookupByLibrary.simpleMessage("取消"),
    "Captured_By_Player": m1,
    "Chess_Bishop_Rule": MessageLookupByLibrary.simpleMessage("象 — 可沿斜線走任意格。"),
    "Chess_Castling_Rule": MessageLookupByLibrary.simpleMessage(
      "王車易位 — 王向車的方向走兩格，再把該車放到王的旁邊。王和車都必須從未移動，中間沒有棋子，並且王不能處於被將軍、經過受攻擊格或落入受攻擊格。",
    ),
    "Chess_Check_Body": MessageLookupByLibrary.simpleMessage(
      "王被將軍時，必須移動王、吃掉進攻棋子或阻擋攻擊。如果沒有合法應對，就是將死，對局結束。",
    ),
    "Chess_Check_Title": MessageLookupByLibrary.simpleMessage("將軍與將死"),
    "Chess_Draws_Body": MessageLookupByLibrary.simpleMessage(
      "逼和、雙方同意、子力不足、三次重複局面，或雙方各連續五十步沒有走兵和吃子時，對局為和棋。",
    ),
    "Chess_Draws_Title": MessageLookupByLibrary.simpleMessage("和棋"),
    "Chess_En_Passant_Rule": MessageLookupByLibrary.simpleMessage(
      "吃過路兵 — 相鄰的對方兵剛從初始位置走兩格時，可以把它當作只走了一格來吃掉，但只能立即執行。",
    ),
    "Chess_Goal_Body": MessageLookupByLibrary.simpleMessage(
      "將死對方的王。將死是指王正受到攻擊，並且沒有任何合法走法可以脫險。",
    ),
    "Chess_Goal_Title": MessageLookupByLibrary.simpleMessage("遊戲目標"),
    "Chess_King_Rule": MessageLookupByLibrary.simpleMessage(
      "王 — 可向任意方向走一格，但不能走入被攻擊的格子。",
    ),
    "Chess_Knight_Rule": MessageLookupByLibrary.simpleMessage(
      "馬 — 走「日」字，即一個方向兩格再向側面一格，並且可以越過其他棋子。",
    ),
    "Chess_Pawn_Rule": MessageLookupByLibrary.simpleMessage(
      "兵 — 向前走一格，首次可走兩格；吃子時向斜前方走一格。",
    ),
    "Chess_Pieces_Title": MessageLookupByLibrary.simpleMessage("棋子的走法"),
    "Chess_Promotion_Rule": MessageLookupByLibrary.simpleMessage(
      "兵升變 — 兵到達最後一排時，可升變為后、車、象或馬。",
    ),
    "Chess_Queen_Rule": MessageLookupByLibrary.simpleMessage(
      "后 — 可沿橫線、直線或斜線走任意格。",
    ),
    "Chess_Rook_Rule": MessageLookupByLibrary.simpleMessage("車 — 可沿橫線或直線走任意格。"),
    "Chess_Room": MessageLookupByLibrary.simpleMessage("國際象棋室"),
    "Chess_Room_Result": MessageLookupByLibrary.simpleMessage(
      "Chess Room 對局結果",
    ),
    "Chess_Setup_Body": MessageLookupByLibrary.simpleMessage(
      "擺放棋盤時，每位玩家的右下角都應為淺色格。底線依次為車、馬、象、后、王、象、馬、車；后放在與自身顏色相同的格子。兵排在前一行，由白方先走。",
    ),
    "Chess_Setup_Title": MessageLookupByLibrary.simpleMessage("棋盤擺放"),
    "Chess_Special_Moves_Title": MessageLookupByLibrary.simpleMessage("特殊走法"),
    "Chess_Tips_Body": MessageLookupByLibrary.simpleMessage(
      "控制中心，儘早出馬和象，透過王車易位保護王，並在每步棋前檢查對手的威脅。",
    ),
    "Chess_Tips_Title": MessageLookupByLibrary.simpleMessage("新手技巧"),
    "Classical_Music_Box": MessageLookupByLibrary.simpleMessage("古典音樂盒"),
    "Clock_Active": MessageLookupByLibrary.simpleMessage("行棋方"),
    "Clock_Black": MessageLookupByLibrary.simpleMessage("黑方"),
    "Clock_White": MessageLookupByLibrary.simpleMessage("白方"),
    "Continue_Game": MessageLookupByLibrary.simpleMessage("繼續對局"),
    "Continue_Game_Description": MessageLookupByLibrary.simpleMessage(
      "從上次停下的地方繼續",
    ),
    "Correct": MessageLookupByLibrary.simpleMessage("正確！將殺。"),
    "Daily_Practice_Complete": MessageLookupByLibrary.simpleMessage(
      "今日已完成 · 繼續練習",
    ),
    "Daily_Practice_Ready": MessageLookupByLibrary.simpleMessage("今天的新挑戰"),
    "Daily_Puzzle": MessageLookupByLibrary.simpleMessage("每日棋題"),
    "Delete": MessageLookupByLibrary.simpleMessage("刪除"),
    "Delete_Game_Failed": MessageLookupByLibrary.simpleMessage("無法刪除此對局，請重試。"),
    "Delete_Game_Message": MessageLookupByLibrary.simpleMessage(
      "此對局將從本裝置中刪除，且無法復原。",
    ),
    "Delete_Game_Title": MessageLookupByLibrary.simpleMessage("刪除此對局？"),
    "Done": MessageLookupByLibrary.simpleMessage("完成"),
    "Draw": MessageLookupByLibrary.simpleMessage("和棋"),
    "Draw_By_Agreement": MessageLookupByLibrary.simpleMessage("和棋 · 雙方議和"),
    "Draw_Fifty_Move_Rule": MessageLookupByLibrary.simpleMessage("和棋 · 五十步規則"),
    "Draw_Insufficient_Material": MessageLookupByLibrary.simpleMessage(
      "和棋 · 子力不足",
    ),
    "Draw_Stalemate": MessageLookupByLibrary.simpleMessage("和棋 · 逼和"),
    "Draw_Threefold_Repetition": MessageLookupByLibrary.simpleMessage(
      "和棋 · 三次重複局面",
    ),
    "Easy": MessageLookupByLibrary.simpleMessage("簡單"),
    "Easy_Unit": MessageLookupByLibrary.simpleMessage("易換算"),
    "Empty_Square": m2,
    "Export_PGN": MessageLookupByLibrary.simpleMessage("複製 PGN"),
    "Extreme": MessageLookupByLibrary.simpleMessage("非常困難"),
    "Falling_Block_Puzzle": MessageLookupByLibrary.simpleMessage("經典俄羅斯掌機方塊"),
    "Find_Best_Move": MessageLookupByLibrary.simpleMessage("找出最佳走法。"),
    "First_Move": MessageLookupByLibrary.simpleMessage("第一步"),
    "Fling_Knife": MessageLookupByLibrary.simpleMessage("西瓜飛刀"),
    "Flip_Board": MessageLookupByLibrary.simpleMessage("翻轉棋盤"),
    "Full_Game_Review": MessageLookupByLibrary.simpleMessage("完整覆盤"),
    "Game_History": MessageLookupByLibrary.simpleMessage("對局記錄"),
    "Game_Replay": MessageLookupByLibrary.simpleMessage("對局重播"),
    "Game_Setup_Description": MessageLookupByLibrary.simpleMessage(
      "選擇適合自己的難度，走出第一步。",
    ),
    "Gameplay_Settings": MessageLookupByLibrary.simpleMessage("對弈設定"),
    "Good_Move": MessageLookupByLibrary.simpleMessage("好棋"),
    "Good_Move_Explanation": MessageLookupByLibrary.simpleMessage(
      "這步棋與引擎建議的最佳選擇十分接近。",
    ),
    "Hard": MessageLookupByLibrary.simpleMessage("困難"),
    "Help_And_Privacy": MessageLookupByLibrary.simpleMessage("協助與私隱"),
    "High_Contrast_Board_Cues": MessageLookupByLibrary.simpleMessage(
      "高對比度棋盤標記",
    ),
    "High_Contrast_Board_Cues_Description":
        MessageLookupByLibrary.simpleMessage("用更清晰的形狀標記合法走法、吃子和將軍。"),
    "Hints": MessageLookupByLibrary.simpleMessage("合法走法"),
    "Hints_Description": MessageLookupByLibrary.simpleMessage(
      "選中棋子時，顯示可以移動到的位置。",
    ),
    "Home_AI_Description": MessageLookupByLibrary.simpleMessage("選擇難度、執棋方和時限"),
    "Home_Local_Description": MessageLookupByLibrary.simpleMessage(
      "與朋友在同一裝置上對弈",
    ),
    "Home_Play_Options": MessageLookupByLibrary.simpleMessage("更多對弈方式"),
    "Home_Practice_Section": MessageLookupByLibrary.simpleMessage("練習"),
    "Home_Subtitle": MessageLookupByLibrary.simpleMessage("下好每一局，精進每一步。"),
    "Home_Training_Description": MessageLookupByLibrary.simpleMessage(
      "戰術練習與開局指導",
    ),
    "How_To_Play_Chess": MessageLookupByLibrary.simpleMessage("國際象棋玩法"),
    "How_To_Play_Intro": MessageLookupByLibrary.simpleMessage(
      "先學習基本規則，再透過訓練練習戰術與開局。",
    ),
    "Image_Guru": MessageLookupByLibrary.simpleMessage("咕嚕濾鏡"),
    "Import": MessageLookupByLibrary.simpleMessage("匯入"),
    "Import_PGN": MessageLookupByLibrary.simpleMessage("匯入 PGN"),
    "Inaccuracy": MessageLookupByLibrary.simpleMessage("不準確"),
    "Inaccuracy_Explanation": MessageLookupByLibrary.simpleMessage(
      "這步棋讓出了局面中的一小部分優勢。",
    ),
    "Increment_Seconds": m3,
    "Instant_Face": MessageLookupByLibrary.simpleMessage("Instant_Face"),
    "Last_Move": MessageLookupByLibrary.simpleMessage("最後一步"),
    "Local_Data_Unavailable": MessageLookupByLibrary.simpleMessage(
      "暫時無法讀取已儲存的資料，請重試。",
    ),
    "Low_Time_Vibration": MessageLookupByLibrary.simpleMessage("時間不足震動提示"),
    "Low_Time_Vibration_Description": MessageLookupByLibrary.simpleMessage(
      "當你的剩餘時間少於 10 秒時震動一次。",
    ),
    "Mate_In_One": MessageLookupByLibrary.simpleMessage("一步將殺"),
    "Mate_In_Two": MessageLookupByLibrary.simpleMessage("兩步將殺"),
    "Material_Advantage": m4,
    "Medium": MessageLookupByLibrary.simpleMessage("中等"),
    "Metronome_Go": MessageLookupByLibrary.simpleMessage("打拍節拍器"),
    "Minesweeper_Go": MessageLookupByLibrary.simpleMessage("經典掃雷"),
    "Mint_Translate": MessageLookupByLibrary.simpleMessage("薄荷翻譯"),
    "Minute_Count": m5,
    "Mistake": MessageLookupByLibrary.simpleMessage("失誤"),
    "Mistake_Explanation": MessageLookupByLibrary.simpleMessage(
      "更強的走法可以保留明顯更好的局面。",
    ),
    "Money_Tracker": MessageLookupByLibrary.simpleMessage("極簡記賬"),
    "More_Apps": MessageLookupByLibrary.simpleMessage("更多App"),
    "Move_Count": m6,
    "Move_Haptics": MessageLookupByLibrary.simpleMessage("走棋震動"),
    "Move_Haptics_Description": MessageLookupByLibrary.simpleMessage(
      "走棋、吃子、將軍和將殺時震動。時間不足提示可獨立設定。",
    ),
    "Move_History": MessageLookupByLibrary.simpleMessage("着法記錄"),
    "Move_History_Description": MessageLookupByLibrary.simpleMessage(
      "對局中以橫向列表顯示已走的着法。",
    ),
    "Move_Of": m7,
    "Next_Move": MessageLookupByLibrary.simpleMessage("下一步"),
    "Next_Puzzle": MessageLookupByLibrary.simpleMessage("下一題"),
    "No_Increment": MessageLookupByLibrary.simpleMessage("無加時"),
    "No_Limit": MessageLookupByLibrary.simpleMessage("不限時"),
    "No_Saved_Games": MessageLookupByLibrary.simpleMessage("完成或匯入的對局會顯示在這裏。"),
    "Not_Now": MessageLookupByLibrary.simpleMessage("暫不"),
    "Novels_Hub": MessageLookupByLibrary.simpleMessage("英文小說站"),
    "Offer_Draw": MessageLookupByLibrary.simpleMessage("提和"),
    "Offer_Draw_Message": MessageLookupByLibrary.simpleMessage("以和棋結束目前對局。"),
    "Offer_Draw_Title": MessageLookupByLibrary.simpleMessage("同意和棋嗎？"),
    "Onlynote": MessageLookupByLibrary.simpleMessage("極簡備忘錄"),
    "Opening_Complete": MessageLookupByLibrary.simpleMessage("變化完成！每一步都正確。"),
    "Opening_Italian": MessageLookupByLibrary.simpleMessage("意大利開局"),
    "Opening_Italian_Description": MessageLookupByLibrary.simpleMessage(
      "快速出子並向薄弱的 f7 格施壓。",
    ),
    "Opening_London": MessageLookupByLibrary.simpleMessage("倫敦體系"),
    "Opening_London_Description": MessageLookupByLibrary.simpleMessage(
      "把黑格象放到兵鏈外，建立穩健的陣型。",
    ),
    "Opening_Move_Prompt": m8,
    "Opening_Queens_Gambit": MessageLookupByLibrary.simpleMessage("后翼棄兵"),
    "Opening_Queens_Gambit_Description": MessageLookupByLibrary.simpleMessage(
      "犧牲翼兵以建立持久的中心控制。",
    ),
    "Opening_Ruy_Lopez": MessageLookupByLibrary.simpleMessage("西班牙開局"),
    "Opening_Ruy_Lopez_Description": MessageLookupByLibrary.simpleMessage(
      "用象早早牽制黑方的中心防守子。",
    ),
    "Opening_Sicilian": MessageLookupByLibrary.simpleMessage("西西里防禦"),
    "Opening_Sicilian_Description": MessageLookupByLibrary.simpleMessage(
      "對白方王兵開局製造不對稱的複雜戰鬥。",
    ),
    "Opening_Trainer": MessageLookupByLibrary.simpleMessage("開局訓練"),
    "Opening_Trainer_Description": MessageLookupByLibrary.simpleMessage(
      "學習五種可靠開局的思路與前幾步走法。",
    ),
    "Opening_Try_Again": MessageLookupByLibrary.simpleMessage("這步不在訓練變化中，請重試。"),
    "Openings_Completed_Count": m9,
    "PGN_Copied": MessageLookupByLibrary.simpleMessage("PGN 已複製到剪貼簿。"),
    "PGN_Imported": MessageLookupByLibrary.simpleMessage("PGN 匯入成功。"),
    "PGN_Invalid": MessageLookupByLibrary.simpleMessage("無法匯入此 PGN。"),
    "Paste_PGN": MessageLookupByLibrary.simpleMessage("貼上 PGN 對局"),
    "Pause_Replay": MessageLookupByLibrary.simpleMessage("暫停"),
    "Pawns_Lost": m10,
    "Pick_Your_Side": MessageLookupByLibrary.simpleMessage("選擇棋子"),
    "Piece_Black_Bishop": MessageLookupByLibrary.simpleMessage("黑象"),
    "Piece_Black_King": MessageLookupByLibrary.simpleMessage("黑王"),
    "Piece_Black_Knight": MessageLookupByLibrary.simpleMessage("黑馬"),
    "Piece_Black_Pawn": MessageLookupByLibrary.simpleMessage("黑兵"),
    "Piece_Black_Queen": MessageLookupByLibrary.simpleMessage("黑后"),
    "Piece_Black_Rook": MessageLookupByLibrary.simpleMessage("黑車"),
    "Piece_On_Square": m11,
    "Piece_Set": MessageLookupByLibrary.simpleMessage("棋子樣式"),
    "Piece_White_Bishop": MessageLookupByLibrary.simpleMessage("白象"),
    "Piece_White_King": MessageLookupByLibrary.simpleMessage("白王"),
    "Piece_White_Knight": MessageLookupByLibrary.simpleMessage("白馬"),
    "Piece_White_Pawn": MessageLookupByLibrary.simpleMessage("白兵"),
    "Piece_White_Queen": MessageLookupByLibrary.simpleMessage("白后"),
    "Piece_White_Rook": MessageLookupByLibrary.simpleMessage("白車"),
    "Play_Vs_AI_From_Here": MessageLookupByLibrary.simpleMessage(
      "從目前局面與 AI 對弈",
    ),
    "Played_Move": MessageLookupByLibrary.simpleMessage("實戰走法"),
    "Practice_Again": MessageLookupByLibrary.simpleMessage("再次練習"),
    "Premium": MessageLookupByLibrary.simpleMessage("進階版"),
    "Premium_Active": MessageLookupByLibrary.simpleMessage("此裝置已啟用進階版。"),
    "Premium_Benefit_History": MessageLookupByLibrary.simpleMessage("完整的對局存檔"),
    "Premium_Benefit_No_Ads": MessageLookupByLibrary.simpleMessage("沒有廣告"),
    "Premium_Benefit_Play": MessageLookupByLibrary.simpleMessage(
      "可用同一 Google Play 帳戶回復購買",
    ),
    "Premium_Benefit_Review": MessageLookupByLibrary.simpleMessage("無限對局覆盤"),
    "Premium_Benefit_Shared": MessageLookupByLibrary.simpleMessage(
      "一次購買，iPhone、iPad 和 Mac 通用",
    ),
    "Premium_Benefit_Themes": MessageLookupByLibrary.simpleMessage(
      "全部棋盤主題與棋子樣式",
    ),
    "Premium_Benefit_Training": MessageLookupByLibrary.simpleMessage(
      "無限題庫習題與全部開局課程",
    ),
    "Premium_Description": MessageLookupByLibrary.simpleMessage(
      "一次購買即可解鎖全部主題、無限訓練與完整對局存檔，並移除廣告。",
    ),
    "Premium_Loading": MessageLookupByLibrary.simpleMessage("正在載入購買選項..."),
    "Premium_Locked_Board_Theme": MessageLookupByLibrary.simpleMessage(
      "此棋盤主題屬於進階版。",
    ),
    "Premium_Locked_History": m12,
    "Premium_Locked_Opening": MessageLookupByLibrary.simpleMessage(
      "此開局課程屬於進階版。",
    ),
    "Premium_Locked_Piece_Theme": MessageLookupByLibrary.simpleMessage(
      "此棋子樣式屬於進階版。",
    ),
    "Premium_Puzzles_Left": m13,
    "Premium_Puzzles_Spent": MessageLookupByLibrary.simpleMessage(
      "今日的免費題庫習題已用完。",
    ),
    "Premium_Reviews_Left": m14,
    "Premium_Reviews_Spent": MessageLookupByLibrary.simpleMessage(
      "今日的免費覆盤次數已用完。",
    ),
    "Premium_Unavailable": MessageLookupByLibrary.simpleMessage("進階版暫時無法使用。"),
    "Premium_Unlimited": MessageLookupByLibrary.simpleMessage("進階版無限使用"),
    "Premium_Unlock": MessageLookupByLibrary.simpleMessage("解鎖進階版"),
    "Premium_Unlock_With_Price": m15,
    "Previous_Move": MessageLookupByLibrary.simpleMessage("上一步"),
    "Privacy_Choices": MessageLookupByLibrary.simpleMessage("私隱選項"),
    "Purchase_Cancelled": MessageLookupByLibrary.simpleMessage("購買已取消。"),
    "Purchase_Failed": MessageLookupByLibrary.simpleMessage("購買失敗，請重試。"),
    "Purchase_In_Progress": MessageLookupByLibrary.simpleMessage("正在購買..."),
    "Purchase_Pending": MessageLookupByLibrary.simpleMessage("購買正在等待批准。"),
    "Purchase_Restored": MessageLookupByLibrary.simpleMessage("購買已恢復，進階版已解鎖。"),
    "Purchase_Success": MessageLookupByLibrary.simpleMessage("購買完成，進階版已解鎖。"),
    "Puzzle_Complete": MessageLookupByLibrary.simpleMessage("棋題完成！"),
    "Puzzle_Easy": MessageLookupByLibrary.simpleMessage("簡單"),
    "Puzzle_Explain_Back_Rank": MessageLookupByLibrary.simpleMessage(
      "兵擋住了王的退路。沿底線將軍，結束對局。",
    ),
    "Puzzle_Explain_Bishop_Mate": MessageLookupByLibrary.simpleMessage(
      "讓象與其他棋子配合，控制王的逃脫格。",
    ),
    "Puzzle_Explain_Combination": MessageLookupByLibrary.simpleMessage(
      "連續將軍，限制對方的應對，最後完成將殺。",
    ),
    "Puzzle_Explain_Fork": MessageLookupByLibrary.simpleMessage(
      "將軍的同時，攻擊另一枚價值較高的棋子。",
    ),
    "Puzzle_Explain_Knight_Mate": MessageLookupByLibrary.simpleMessage(
      "用馬將軍，同時讓其他棋子控制王的逃脫格。",
    ),
    "Puzzle_Explain_Promotion": MessageLookupByLibrary.simpleMessage(
      "讓兵安全升變，獲得一個后。",
    ),
    "Puzzle_Explain_Queen_Net": MessageLookupByLibrary.simpleMessage(
      "讓后與支援棋子配合，控制所有逃脫格。",
    ),
    "Puzzle_Explain_Rook_Mate": MessageLookupByLibrary.simpleMessage(
      "封鎖王的逃脫格，再沿棋盤邊緣將軍。",
    ),
    "Puzzle_Hard": MessageLookupByLibrary.simpleMessage("困難"),
    "Puzzle_Hint": MessageLookupByLibrary.simpleMessage("顯示提示"),
    "Puzzle_Instruction": MessageLookupByLibrary.simpleMessage(
      "輪到白方或黑方。找出一步將殺。",
    ),
    "Puzzle_Library": MessageLookupByLibrary.simpleMessage("棋題庫"),
    "Puzzle_Library_Description": MessageLookupByLibrary.simpleMessage(
      "按主題自由練習，進度會儲存在此裝置上。",
    ),
    "Puzzle_Line_Progress": MessageLookupByLibrary.simpleMessage("繼續組合戰術"),
    "Puzzle_Medium": MessageLookupByLibrary.simpleMessage("中等"),
    "Puzzle_Number": m16,
    "Puzzle_Position_Escape": m17,
    "Puzzle_Position_Fork": m18,
    "Puzzle_Position_Line": m19,
    "Puzzle_Position_Mate": m20,
    "Puzzle_Position_Move": m21,
    "Puzzle_Position_Pawns": m22,
    "Puzzle_Position_Promotion": m23,
    "Puzzle_Position_Reply": m24,
    "Puzzle_Position_Support": m25,
    "Puzzle_Practice_Next": MessageLookupByLibrary.simpleMessage("繼續練習"),
    "Puzzle_Solved": MessageLookupByLibrary.simpleMessage("今日棋題已完成。"),
    "Puzzle_Streak": m26,
    "Puzzle_Why_This_Works": MessageLookupByLibrary.simpleMessage("為何這步有效"),
    "Puzzles_Completed_Count": m27,
    "Puzzles_Solved": m28,
    "Quick_Play": MessageLookupByLibrary.simpleMessage("快速對局"),
    "Quick_Play_Description": MessageLookupByLibrary.simpleMessage(
      "使用上次的設定與 AI 對戰",
    ),
    "Redo_Move": MessageLookupByLibrary.simpleMessage("重做走法"),
    "Rematch": MessageLookupByLibrary.simpleMessage("再玩一局"),
    "Remove_Ads": MessageLookupByLibrary.simpleMessage("移除廣告"),
    "Replace_Unfinished_Game": MessageLookupByLibrary.simpleMessage("開始新對局？"),
    "Replace_Unfinished_Game_Description": MessageLookupByLibrary.simpleMessage(
      "未完成的對局將被取代。",
    ),
    "Replay": MessageLookupByLibrary.simpleMessage("重播"),
    "Resign": MessageLookupByLibrary.simpleMessage("認輸"),
    "Resign_Game_Message": MessageLookupByLibrary.simpleMessage(
      "這將結束目前對局並記為負局。",
    ),
    "Resign_Game_Title": MessageLookupByLibrary.simpleMessage("確定認輸嗎？"),
    "Restore_Not_Found": MessageLookupByLibrary.simpleMessage("找不到之前的進階版購買記錄。"),
    "Restore_Purchases": MessageLookupByLibrary.simpleMessage("恢復購買"),
    "Resume_Game_Unavailable": MessageLookupByLibrary.simpleMessage(
      "無法恢復此對局。你可以開始新對局。",
    ),
    "Retry": MessageLookupByLibrary.simpleMessage("重試"),
    "Retry_Turning_Point": MessageLookupByLibrary.simpleMessage("重試關鍵局面"),
    "Review": MessageLookupByLibrary.simpleMessage("復盤"),
    "Review_Game": MessageLookupByLibrary.simpleMessage("復盤對局"),
    "Review_Move_Title": m29,
    "Saving_Ambulance": MessageLookupByLibrary.simpleMessage("拯救救護車!"),
    "Settings": MessageLookupByLibrary.simpleMessage("設置"),
    "Share": MessageLookupByLibrary.simpleMessage("分享"),
    "Share_Result": MessageLookupByLibrary.simpleMessage("分享賽果"),
    "Sharing_Result": MessageLookupByLibrary.simpleMessage("正在製作賽果卡片…"),
    "Shows": MessageLookupByLibrary.simpleMessage("Shows"),
    "Simple_Calculator": MessageLookupByLibrary.simpleMessage("極簡計算器"),
    "Sound": MessageLookupByLibrary.simpleMessage("音效"),
    "Sound_Description": MessageLookupByLibrary.simpleMessage(
      "點按按鈕及移動棋子時播放音效。",
    ),
    "Stalemate": MessageLookupByLibrary.simpleMessage("和棋"),
    "Start": MessageLookupByLibrary.simpleMessage("開始"),
    "Sudoku_Lover": MessageLookupByLibrary.simpleMessage("數獨迷"),
    "Theme_Back_Rank": MessageLookupByLibrary.simpleMessage("底線將殺"),
    "Theme_Bishop_Mate": MessageLookupByLibrary.simpleMessage("象將殺"),
    "Theme_Checkmate": MessageLookupByLibrary.simpleMessage("將殺"),
    "Theme_Combination": MessageLookupByLibrary.simpleMessage("組合戰術"),
    "Theme_Double_Attack": MessageLookupByLibrary.simpleMessage("雙重攻擊"),
    "Theme_Forks": MessageLookupByLibrary.simpleMessage("馬的雙攻"),
    "Theme_Knight_Mate": MessageLookupByLibrary.simpleMessage("馬將殺"),
    "Theme_Promotion": MessageLookupByLibrary.simpleMessage("兵升變"),
    "Theme_Queen_Net": MessageLookupByLibrary.simpleMessage("后將殺"),
    "Theme_Rook_Mate": MessageLookupByLibrary.simpleMessage("車將殺"),
    "Time_Increment": MessageLookupByLibrary.simpleMessage("每步加時"),
    "Time_Limit": MessageLookupByLibrary.simpleMessage("時間限制"),
    "Time_Ran_Out": MessageLookupByLibrary.simpleMessage("超時"),
    "Tip": MessageLookupByLibrary.simpleMessage("推薦走法"),
    "Tip_Button": MessageLookupByLibrary.simpleMessage("走法推薦按鈕"),
    "Tip_Button_Description": MessageLookupByLibrary.simpleMessage(
      "顯示按鈕，為你推薦更好的走法。",
    ),
    "Training": MessageLookupByLibrary.simpleMessage("訓練"),
    "Training_Description": MessageLookupByLibrary.simpleMessage(
      "選擇專項棋題練習，或學習可靠的開局變化。",
    ),
    "Training_Progress": MessageLookupByLibrary.simpleMessage("練習進度"),
    "Training_Progress_Unavailable": MessageLookupByLibrary.simpleMessage(
      "暫時無法讀取進度，請重試。",
    ),
    "Try_Again": MessageLookupByLibrary.simpleMessage("差一點，再試一次"),
    "Turning_Point_Compare": MessageLookupByLibrary.simpleMessage(
      "比較你的走法與建議走法。",
    ),
    "Turning_Point_Found": MessageLookupByLibrary.simpleMessage("你找到了一步好棋。"),
    "Turning_Point_Prompt": MessageLookupByLibrary.simpleMessage(
      "在這個局面中找出更強的走法。",
    ),
    "Two_Players": MessageLookupByLibrary.simpleMessage("二人對戰"),
    "Undo": MessageLookupByLibrary.simpleMessage("撤銷/悔棋"),
    "Undo_Description": MessageLookupByLibrary.simpleMessage("允許悔棋和重做走法。"),
    "Undo_Move": MessageLookupByLibrary.simpleMessage("悔棋"),
    "Unfinished": MessageLookupByLibrary.simpleMessage("未完成的對局"),
    "Vs_AI_Player": MessageLookupByLibrary.simpleMessage("設定人機對弈"),
    "We_Play_Piano": MessageLookupByLibrary.simpleMessage("彈鋼琴"),
    "White": MessageLookupByLibrary.simpleMessage("白棋"),
    "White_In_Check": MessageLookupByLibrary.simpleMessage("白方被將軍"),
    "White_Resigned": MessageLookupByLibrary.simpleMessage("黑方勝 · 白方認輸"),
    "White_Wins": MessageLookupByLibrary.simpleMessage("白棋獲勝！"),
    "Whites_Turn": MessageLookupByLibrary.simpleMessage("輪到白棋"),
    "World_Weather_Live": MessageLookupByLibrary.simpleMessage("極簡天氣"),
    "Yes_Habit": MessageLookupByLibrary.simpleMessage("簽簽習慣"),
    "You_Lose": MessageLookupByLibrary.simpleMessage("你輸了"),
    "You_Resigned": MessageLookupByLibrary.simpleMessage("您已認輸"),
    "You_Win": MessageLookupByLibrary.simpleMessage("你贏了"),
    "Your_Move": MessageLookupByLibrary.simpleMessage("你的走法"),
    "Your_Turn": MessageLookupByLibrary.simpleMessage("請下棋子"),
  };
}
