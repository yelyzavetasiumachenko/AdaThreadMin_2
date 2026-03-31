pragma Style_Checks (Off);

with Ada.Text_IO; 
use Ada.Text_IO;
with Ada.Numerics.Discrete_Random; -- Підключаємо бібліотеку для генерації випадкових чисел
with Ada.Unchecked_Deallocation;

procedure Task1 is

   Dim : constant Integer := 1_000_000_000; -- Кількість елементів масиву
   Thread_Num : constant Integer := 25; -- Кількість потоків

   -- Створюємо масив у великій пам'яті (Heap) за допомогою вказівника
   type Int_Array is array(1 .. Dim) of Integer;
   type Int_Array_Ptr is access Int_Array;
   Arr : Int_Array_Ptr := new Int_Array;

   procedure Free_Array is new Ada.Unchecked_Deallocation
     (Object => Int_Array, 
      Name   => Int_Array_Ptr);

   -- Налаштування генератора випадкових чисел для індексів
   subtype Index_Range is Integer range 1 .. Dim;
   package Random_Index is new Ada.Numerics.Discrete_Random (Index_Range);
   use Random_Index;
   Gen : Generator;

   -- Процедура ініціалізації масиву
   procedure Init_Arr is
      Random_Idx : Integer;
   begin
      for I in 1 .. Dim loop
         Arr(I) := I; -- Заповнюємо додатними числами
      end loop;
      
      -- Генеруємо випадковий індекс та записуємо від'ємне число
      Reset(Gen);
      Random_Idx := Random(Gen);
      Arr(Random_Idx) := -9999;
      
      Put_Line("Control: Negative number (" & Integer'Image(Arr(Random_Idx)) & ") generated at index: " & Integer'Image(Random_Idx));
   end Init_Arr;

   -- Захищений об'єкт (Монітор) для синхронізації результатів
   protected Part_Manager is
      procedure Collect_Min(Local_Min : in Integer; Local_Index : in Integer);
      entry Get_Min(Final_Min : out Integer; Final_Index : out Integer);
   private
      Tasks_Count  : Integer := 0;
      Global_Min   : Integer := Integer'Last; -- Integer'Last - це як Integer.MAX_VALUE
      Global_Index : Integer := -1;
   end Part_Manager;

   protected body Part_Manager is
      -- Процедура виконується з гарантією взаємного виключення (тільки один потік одночасно)
      procedure Collect_Min(Local_Min : in Integer; Local_Index : in Integer) is
      begin
         if Local_Min < Global_Min then
            Global_Min := Local_Min;
            Global_Index := Local_Index;
         end if;
         Tasks_Count := Tasks_Count + 1;
      end Collect_Min;

      -- Точка входу: потік чекатиме тут, поки умова (Tasks_Count = Thread_Num) не стане істинною
      entry Get_Min(Final_Min : out Integer; Final_Index : out Integer) when Tasks_Count = Thread_Num is
      begin
         Final_Min := Global_Min;
         Final_Index := Global_Index;
      end Get_Min;
   end Part_Manager;

   -- Оголошення типу задачі (потоку)
   task type Starter_Thread is
      entry Start(Start_Index, Finish_Index : in Integer);
   end Starter_Thread;

   -- Тіло задачі (що саме робить потік)
   task body Starter_Thread is
      Local_Min   : Integer := Integer'Last;
      Local_Index : Integer := -1;
      Start_Idx, Finish_Idx : Integer;
   begin
      -- Блок accept: задача чекає, поки їй не передадуть параметри для старту
      accept Start(Start_Index, Finish_Index : in Integer) do
         Start_Idx := Start_Index;
         Finish_Idx := Finish_Index;
      end Start;

      -- Пошук мінімуму у своїй частині
      for I in Start_Idx .. Finish_Idx loop
         if Arr(I) < Local_Min then
            Local_Min := Arr(I);
            Local_Index := I;
         end if;
      end loop;

      -- Синхронізована передача результату до захищеного об'єкта
      Part_Manager.Collect_Min(Local_Min, Local_Index);
   end Starter_Thread;

   -- Процедура керування потоками та розбиття масиву
   procedure Parallel_Min(Result_Min : out Integer; Result_Index : out Integer) is
      -- Створюємо масив потоків
      Threads : array(1 .. Thread_Num) of Starter_Thread;
      Chunk_Size : Integer := Dim / Thread_Num;
      Start_Idx, Finish_Idx : Integer;
   begin
      -- Автоматичне розбиття масиву
      for I in 1 .. Thread_Num loop
         Start_Idx := (I - 1) * Chunk_Size + 1;
         if I = Thread_Num then
            Finish_Idx := Dim; -- Останній потік забирає залишок
         else
            Finish_Idx := I * Chunk_Size;
         end if;
         
         -- Передаємо межі у задачу (це її розблоковує і вона починає обчислення)
         Threads(I).Start(Start_Idx, Finish_Idx);
      end loop;

      -- Головний потік чекає на результати
      Part_Manager.Get_Min(Result_Min, Result_Index);
   end Parallel_Min;

   -- Змінні для збереження фінального результату
   Final_Min, Final_Index : Integer;

begin
   Put_Line("Array size: " & Integer'Image(Dim) & ", threads: " & Integer'Image(Thread_Num));
   Init_Arr;
   
   -- Запуск багатопотокового пошуку
   Parallel_Min(Final_Min, Final_Index);
   
   -- Виведення результату
   Put_Line("Multithreaded search -> Min: " & Integer'Image(Final_Min) & ", Index: " & Integer'Image(Final_Index));
   
   -- Звільнення пам'яті
   Free_Array(Arr);
end Task1;