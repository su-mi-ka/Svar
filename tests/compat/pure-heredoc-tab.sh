cat <<-'TABBED'
	body line
		x = sh("kept")
	@expect("kept too")
	TABBED
