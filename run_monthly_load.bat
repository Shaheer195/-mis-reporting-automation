sqlcmd -S .\SQLEXPRESS -d MISDB -E -C -b -Q "EXEC rpt.usp_RunMonthlyLoad" -o "C:\MIS REPORT ANALYSIS PROJECT\MIS\logs\load.log"
